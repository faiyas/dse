import React, { useContext, useState, useMemo } from 'react';
import { AppContext } from '../context/AppContext';
import { formatCurrency, getConfigForClassGender, getTailoringCostRate } from '../utils/calculations';
import { Printer } from 'lucide-react';

const GovtAnnexureReport = () => {
  const {
    regions, schools, studentCounts,
    uniformConfigurations, tailoringCosts, textbooks, uniformItems,
    notebookItems, notebookConfigurations
  } = useContext(AppContext);

  // Advanced Filters
  const [schoolTypeFilter, setSchoolTypeFilter] = useState('All');
  const [additionalStudentsPct, setAdditionalStudentsPct] = useState(5);
  const [uniformPairsMultiplier, setUniformPairsMultiplier] = useState(2);
  const [textbookDiscountPct, setTextbookDiscountPct] = useState(0);
  const [selectedRegionT2, setSelectedRegionT2] = useState('Puducherry');
  const [activeT2Tab, setActiveT2Tab] = useState('cloth'); // cloth, ncert, samacheer, notebook

  const [budgetAllotment, setBudgetAllotment] = useState({
    PDY: { OEBC: 189580000, SC: 64000000 },
    KKL: { OEBC: 43500000, SC: 16210000 },
    MAHE: { OEBC: 6565000, SC: 0 },
    YANAM: { OEBC: 3900000, SC: 900000 }
  });

  const [shoesCost, setShoesCost] = useState({
    PDY: { OEBC: 26599500, SC: 10149500 },
    KKL: { OEBC: 0, SC: 0 },
    MAHE: { OEBC: 0, SC: 0 },
    YANAM: { OEBC: 0, SC: 0 }
  });

  const [samacheerExpostCost, setSamacheerExpostCost] = useState({
    PDY: { OEBC: 8401753, SC: 3667295 },
    KKL: { OEBC: 2885901, SC: 1044240 },
    MAHE: { OEBC: 0, SC: 0 },
    YANAM: { OEBC: 0, SC: 0 }
  });

  const handlePrint = () => {
    window.print();
  };

  const getFilteredSchools = () => {
    return schools.filter(s => {
      if (schoolTypeFilter !== 'All' && s.schoolType !== schoolTypeFilter) return false;
      return true;
    });
  };

  const getRegionKey = (regionName) => {
    if (!regionName) return 'PDY';
    const rn = regionName.toLowerCase();
    if (rn.includes('karaikal')) return 'KKL';
    if (rn.includes('mahe')) return 'MAHE';
    if (rn.includes('yanam')) return 'YANAM';
    return 'PDY';
  };

  // --- Table 1 Calculations ---
  const t1Data = useMemo(() => {
    const data = {
      ncert: { PDY: { OEBC: 0, SC: 0 }, KKL: { OEBC: 0, SC: 0 }, MAHE: { OEBC: 0, SC: 0 }, YANAM: { OEBC: 0, SC: 0 } },
      samacheer: { PDY: { OEBC: 0, SC: 0 }, KKL: { OEBC: 0, SC: 0 }, MAHE: { OEBC: 0, SC: 0 }, YANAM: { OEBC: 0, SC: 0 } },
      uniforms: { PDY: { OEBC: 0, SC: 0 }, KKL: { OEBC: 0, SC: 0 }, MAHE: { OEBC: 0, SC: 0 }, YANAM: { OEBC: 0, SC: 0 } },
      stitching: { PDY: { OEBC: 0, SC: 0 }, KKL: { OEBC: 0, SC: 0 }, MAHE: { OEBC: 0, SC: 0 }, YANAM: { OEBC: 0, SC: 0 } }
    };

    const fs = getFilteredSchools();
    fs.forEach(school => {
      const reg = getRegionKey(school.region);
      const scs = studentCounts.filter(c => c.schoolId === school.id);
      
      scs.forEach(sc => {
        ['OEBC', 'SC'].forEach(cat => {
          let b = 0, g = 0;
          if (sc.casteCounts) {
            if (cat === 'SC') {
              b = sc.casteCounts['SC']?.boysCount || 0;
              g = sc.casteCounts['SC']?.girlsCount || 0;
            } else {
              ['General', 'OBC', 'MBC', 'EBC', 'BCM', 'BT'].forEach(cc => {
                b += sc.casteCounts[cc]?.boysCount || 0;
                g += sc.casteCounts[cc]?.girlsCount || 0;
              });
            }
          } else {
            if (cat === 'OEBC') {
              b = sc.boysCount || 0;
              g = sc.girlsCount || 0;
            }
          }

          if (additionalStudentsPct > 0) {
            b = Math.ceil(b * (1 + additionalStudentsPct / 100));
            g = Math.ceil(g * (1 + additionalStudentsPct / 100));
          }

          const totalS = b + g;
          if (totalS === 0) return;

          // Books
          const classBooks = textbooks.filter(t => String(t.classId) === String(sc.classId));
          let ncertCost = 0;
          let samacheerCost = 0;
          classBooks.forEach(bk => {
            const price = bk.price * (1 - textbookDiscountPct / 100);
            if (bk.syllabus === 'NCERT') ncertCost += price * totalS;
            if (bk.syllabus === 'Samacheer') samacheerCost += price * totalS;
          });

          data.ncert[reg][cat] += ncertCost;
          data.samacheer[reg][cat] += samacheerCost;

          // Uniforms
          const bConf = getConfigForClassGender(uniformConfigurations, sc.classId, 'Boys');
          const gConf = getConfigForClassGender(uniformConfigurations, sc.classId, 'Girls');
          
          let uCost = 0;
          if (bConf && bConf.items) {
            bConf.items.forEach(ci => {
              const uItem = uniformItems.find(i => i.id === ci.itemId);
              if (uItem) uCost += (b * uniformPairsMultiplier * ci.quantity * uItem.ratePerMeter);
            });
          }
          if (gConf && gConf.items) {
            gConf.items.forEach(ci => {
              const uItem = uniformItems.find(i => i.id === ci.itemId);
              if (uItem) uCost += (g * uniformPairsMultiplier * ci.quantity * uItem.ratePerMeter);
            });
          }
          data.uniforms[reg][cat] += uCost;

          // Stitching
          const tRateB = getTailoringCostRate(tailoringCosts, sc.classId, 'Boys');
          const tRateG = getTailoringCostRate(tailoringCosts, sc.classId, 'Girls');
          data.stitching[reg][cat] += (b * uniformPairsMultiplier * tRateB) + (g * uniformPairsMultiplier * tRateG);
        });
      });
    });

    return data;
  }, [schools, studentCounts, textbooks, uniformConfigurations, uniformItems, tailoringCosts, schoolTypeFilter, additionalStudentsPct, textbookDiscountPct, uniformPairsMultiplier]);

  const renderCell = (val) => formatCurrency(val || 0).replace('.00', '');

  const calcRowTotal = (obj, cat) => obj.PDY[cat] + obj.KKL[cat] + obj.MAHE[cat] + obj.YANAM[cat];
  const calcFullTotal = (obj) => calcRowTotal(obj, 'OEBC') + calcRowTotal(obj, 'SC');
  const regList = ['PDY', 'KKL', 'MAHE', 'YANAM'];

  // Table 2-5 Calculations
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
    const targetRegionKey = getRegionKey(selectedRegionT2);
    const matDataMap = {};

    let matRowsList = [];
    if (type === 'cloth') matRowsList = ['Shirt material for 2 nos', 'Pant material for 2 nos', 'Skirt for 2 nos', 'Chudi pant for 2 nos', 'Overcoat material for 2 nos'];
    else if (type === 'ncert' || type === 'samacheer') {
      const syl = type === 'ncert' ? 'NCERT' : 'Samacheer';
      const bks = textbooks.filter(t => t.syllabus === syl);
      matRowsList = [...new Set(bks.map(t => t.name))];
      bks.forEach(bk => {
        if (!matDataMap[bk.name]) matDataMap[bk.name] = { oldStock: 0, cost: Number(bk.rate) || 0 };
        matDataMap[bk.name].oldStock += (bk.oldStock || 0);
      });
    }
    else if (type === 'notebook') {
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

  const matrixData = useMemo(() => generateMatrixData(activeT2Tab), [
    activeT2Tab, schools, studentCounts, uniformConfigurations, uniformItems, textbooks, notebookItems, notebookConfigurations, casteCategories,
    selectedRegionT2, additionalStudentsPct, uniformPairsMultiplier
  ]);

  const renderT2Cell = (val, isMet) => {
    if (!val || val === 0) return '';
    if (isMet && activeT2Tab === 'cloth') return val.toFixed(2);
    return val;
  };

  const extendedCols = ['Old Stock', 'Net Requirement', 'Unit Cost', 'Total Cost'];
  const cols = activeT2Tab === 'cloth' ? t2Columns : [...t2Columns, ...extendedCols];

  return (
    <div className="page-container">
      <style>{`
        @media print {
          .controls-panel, .page-header, .sidebar, .header, .tabs-container { display: none !important; }
          .page-container { margin: 0; padding: 0; width: 100%; max-width: 100%; }
          @page { size: landscape; margin: 10mm; }
          .data-table th, .data-table td { padding: 4px; font-size: 8pt; border: 1px solid #000; }
          .data-table { border-collapse: collapse; width: 100%; page-break-after: always; }
        }
        .excel-input { width: 100%; border: none; background: transparent; font-family: inherit; font-size: inherit; outline: none; text-align: right; }
        .excel-input:hover { background: #f1f5f9; }
      `}</style>
      <div className="page-header" style={{ display: 'flex', justifyContent: 'space-between' }}>
        <div>
          <h1 className="page-title">Government Annexure Reports</h1>
          <p className="page-subtitle">Exact matching formats for official procurement annexures</p>
        </div>
        <div>
          <button className="btn btn-secondary" onClick={handlePrint} style={{ padding: '8px 16px', fontSize: '0.85rem' }}>
            <Printer size={15} /> Print Annexures
          </button>
        </div>
      </div>

      <div className="card controls-panel" style={{ padding: '24px', marginBottom: '24px' }}>
        <h4 style={{ marginBottom: '16px' }}>Annexure Generation Parameters</h4>
        <div style={{ display: 'flex', gap: '16px', flexWrap: 'wrap' }}>
          <div style={{ display: 'flex', flexDirection: 'column', gap: '4px' }}>
            <span style={{ fontSize: '0.75rem', fontWeight: '600' }}>School Type:</span>
            <select className="select-filter" value={schoolTypeFilter} onChange={e => setSchoolTypeFilter(e.target.value)}>
              <option value="All">All Types</option>
              <option value="GOVT">Government</option>
              <option value="AIDED">Govt-Aided</option>
            </select>
          </div>
          <div style={{ display: 'flex', flexDirection: 'column', gap: '4px' }}>
            <span style={{ fontSize: '0.75rem', fontWeight: '600' }}>Additional Students (%):</span>
            <input type="number" className="select-filter" value={additionalStudentsPct} onChange={e => setAdditionalStudentsPct(Number(e.target.value))} />
          </div>
          <div style={{ display: 'flex', flexDirection: 'column', gap: '4px' }}>
            <span style={{ fontSize: '0.75rem', fontWeight: '600' }}>Uniform Pairs:</span>
            <select className="select-filter" value={uniformPairsMultiplier} onChange={e => setUniformPairsMultiplier(Number(e.target.value))}>
              <option value={1}>1 Pair</option>
              <option value={2}>2 Pairs</option>
              <option value={3}>3 Pairs</option>
            </select>
          </div>
          <div style={{ display: 'flex', flexDirection: 'column', gap: '4px' }}>
            <span style={{ fontSize: '0.75rem', fontWeight: '600' }}>Textbook Discount (%):</span>
            <input type="number" className="select-filter" value={textbookDiscountPct} onChange={e => setTextbookDiscountPct(Number(e.target.value))} />
          </div>
        </div>
      </div>

      {/* --- TABLE 1: PROCUREMENT BUDGET BOOKED DETAILS --- */}
      <div className="card" style={{ padding: '16px', marginBottom: '32px' }}>
        <h2 style={{ textAlign: 'center', marginBottom: '8px', fontSize: '1.1rem', fontWeight: 'bold' }}>PROCUREMENT BUDGET BOOKED DETAILS 2026-2027</h2>
        <div className="table-container" style={{ overflowX: 'auto' }}>
          <table className="data-table" style={{ borderCollapse: 'collapse', width: '100%', fontSize: '0.85rem' }}>
            <thead>
              <tr>
                <th rowSpan="2" style={{ border: '1px solid #000' }}>ITEM</th>
                <th colSpan="5" style={{ border: '1px solid #000', textAlign: 'center' }}>OEBC</th>
                <th colSpan="5" style={{ border: '1px solid #000', textAlign: 'center' }}>SC</th>
                <th rowSpan="2" style={{ border: '1px solid #000', textAlign: 'center' }}>TOTAL</th>
              </tr>
              <tr>
                {regList.map(r => <th key={`o_${r}`} style={{ border: '1px solid #000' }}>{r}</th>)}
                <th style={{ border: '1px solid #000' }}>TOTAL</th>
                {regList.map(r => <th key={`s_${r}`} style={{ border: '1px solid #000' }}>{r}</th>)}
                <th style={{ border: '1px solid #000' }}>TOTAL</th>
              </tr>
            </thead>
            <tbody>
              <tr>
                <td style={{ border: '1px solid #000', fontWeight: 'bold' }}>FUND PROVIDED IN BUDGET</td>
                {regList.map(r => <td key={`fb_o_${r}`} style={{ border: '1px solid #000' }}><input className="excel-input" value={budgetAllotment[r].OEBC} onChange={e=>setBudgetAllotment(p=>({...p, [r]:{...p[r], OEBC:Number(e.target.value)}}))} /></td>)}
                <td style={{ border: '1px solid #000', fontWeight: 'bold', textAlign: 'right' }}>{renderCell(calcRowTotal(budgetAllotment, 'OEBC'))}</td>
                {regList.map(r => <td key={`fb_s_${r}`} style={{ border: '1px solid #000' }}><input className="excel-input" value={budgetAllotment[r].SC} onChange={e=>setBudgetAllotment(p=>({...p, [r]:{...p[r], SC:Number(e.target.value)}}))} /></td>)}
                <td style={{ border: '1px solid #000', fontWeight: 'bold', textAlign: 'right' }}>{renderCell(calcRowTotal(budgetAllotment, 'SC'))}</td>
                <td style={{ border: '1px solid #000', fontWeight: 'bold', textAlign: 'right' }}>{renderCell(calcFullTotal(budgetAllotment))}</td>
              </tr>
              
              <tr>
                <td style={{ border: '1px solid #000', fontWeight: 'bold' }}>NCERT TEXTBOOKS</td>
                {regList.map(r => <td key={`nc_o_${r}`} style={{ border: '1px solid #000', textAlign: 'right' }}>{renderCell(t1Data.ncert[r].OEBC)}</td>)}
                <td style={{ border: '1px solid #000', fontWeight: 'bold', textAlign: 'right' }}>{renderCell(calcRowTotal(t1Data.ncert, 'OEBC'))}</td>
                {regList.map(r => <td key={`nc_s_${r}`} style={{ border: '1px solid #000', textAlign: 'right' }}>{renderCell(t1Data.ncert[r].SC)}</td>)}
                <td style={{ border: '1px solid #000', fontWeight: 'bold', textAlign: 'right' }}>{renderCell(calcRowTotal(t1Data.ncert, 'SC'))}</td>
                <td style={{ border: '1px solid #000', fontWeight: 'bold', textAlign: 'right' }}>{renderCell(calcFullTotal(t1Data.ncert))}</td>
              </tr>

              <tr style={{ background: '#f8fafc' }}>
                <td style={{ border: '1px solid #000', fontWeight: 'bold' }}>BALANCE</td>
                {regList.map(r => <td key={`b1_o_${r}`} style={{ border: '1px solid #000', textAlign: 'right' }}>{renderCell(budgetAllotment[r].OEBC - t1Data.ncert[r].OEBC)}</td>)}
                <td style={{ border: '1px solid #000', fontWeight: 'bold', textAlign: 'right' }}>{renderCell(calcRowTotal(budgetAllotment, 'OEBC') - calcRowTotal(t1Data.ncert, 'OEBC'))}</td>
                {regList.map(r => <td key={`b1_s_${r}`} style={{ border: '1px solid #000', textAlign: 'right' }}>{renderCell(budgetAllotment[r].SC - t1Data.ncert[r].SC)}</td>)}
                <td style={{ border: '1px solid #000', fontWeight: 'bold', textAlign: 'right' }}>{renderCell(calcRowTotal(budgetAllotment, 'SC') - calcRowTotal(t1Data.ncert, 'SC'))}</td>
                <td style={{ border: '1px solid #000', fontWeight: 'bold', textAlign: 'right' }}>{renderCell(calcFullTotal(budgetAllotment) - calcFullTotal(t1Data.ncert))}</td>
              </tr>

              <tr>
                <td style={{ border: '1px solid #000', fontWeight: 'bold' }}>SAMACHEER KALVI</td>
                {regList.map(r => <td key={`sm_o_${r}`} style={{ border: '1px solid #000', textAlign: 'right' }}>{renderCell(t1Data.samacheer[r].OEBC)}</td>)}
                <td style={{ border: '1px solid #000', fontWeight: 'bold', textAlign: 'right' }}>{renderCell(calcRowTotal(t1Data.samacheer, 'OEBC'))}</td>
                {regList.map(r => <td key={`sm_s_${r}`} style={{ border: '1px solid #000', textAlign: 'right' }}>{renderCell(t1Data.samacheer[r].SC)}</td>)}
                <td style={{ border: '1px solid #000', fontWeight: 'bold', textAlign: 'right' }}>{renderCell(calcRowTotal(t1Data.samacheer, 'SC'))}</td>
                <td style={{ border: '1px solid #000', fontWeight: 'bold', textAlign: 'right' }}>{renderCell(calcFullTotal(t1Data.samacheer))}</td>
              </tr>

              <tr style={{ background: '#f8fafc' }}>
                <td style={{ border: '1px solid #000', fontWeight: 'bold' }}>BALANCE</td>
                {regList.map(r => <td key={`b2_o_${r}`} style={{ border: '1px solid #000', textAlign: 'right' }}>{renderCell(budgetAllotment[r].OEBC - t1Data.ncert[r].OEBC - t1Data.samacheer[r].OEBC)}</td>)}
                <td style={{ border: '1px solid #000', fontWeight: 'bold', textAlign: 'right' }}>{renderCell(calcRowTotal(budgetAllotment, 'OEBC') - calcRowTotal(t1Data.ncert, 'OEBC') - calcRowTotal(t1Data.samacheer, 'OEBC'))}</td>
                {regList.map(r => <td key={`b2_s_${r}`} style={{ border: '1px solid #000', textAlign: 'right' }}>{renderCell(budgetAllotment[r].SC - t1Data.ncert[r].SC - t1Data.samacheer[r].SC)}</td>)}
                <td style={{ border: '1px solid #000', fontWeight: 'bold', textAlign: 'right' }}>{renderCell(calcRowTotal(budgetAllotment, 'SC') - calcRowTotal(t1Data.ncert, 'SC') - calcRowTotal(t1Data.samacheer, 'SC'))}</td>
                <td style={{ border: '1px solid #000', fontWeight: 'bold', textAlign: 'right' }}>{renderCell(calcFullTotal(budgetAllotment) - calcFullTotal(t1Data.ncert) - calcFullTotal(t1Data.samacheer))}</td>
              </tr>

              <tr>
                <td style={{ border: '1px solid #000', fontWeight: 'bold' }}>SHOES</td>
                {regList.map(r => <td key={`sh_o_${r}`} style={{ border: '1px solid #000' }}><input className="excel-input" value={shoesCost[r].OEBC} onChange={e=>setShoesCost(p=>({...p, [r]:{...p[r], OEBC:Number(e.target.value)}}))} /></td>)}
                <td style={{ border: '1px solid #000', fontWeight: 'bold', textAlign: 'right' }}>{renderCell(calcRowTotal(shoesCost, 'OEBC'))}</td>
                {regList.map(r => <td key={`sh_s_${r}`} style={{ border: '1px solid #000' }}><input className="excel-input" value={shoesCost[r].SC} onChange={e=>setShoesCost(p=>({...p, [r]:{...p[r], SC:Number(e.target.value)}}))} /></td>)}
                <td style={{ border: '1px solid #000', fontWeight: 'bold', textAlign: 'right' }}>{renderCell(calcRowTotal(shoesCost, 'SC'))}</td>
                <td style={{ border: '1px solid #000', fontWeight: 'bold', textAlign: 'right' }}>{renderCell(calcFullTotal(shoesCost))}</td>
              </tr>

              <tr style={{ background: '#f8fafc' }}>
                <td style={{ border: '1px solid #000', fontWeight: 'bold' }}>BALANCE</td>
                {regList.map(r => <td key={`b3_o_${r}`} style={{ border: '1px solid #000', textAlign: 'right' }}>{renderCell(budgetAllotment[r].OEBC - t1Data.ncert[r].OEBC - t1Data.samacheer[r].OEBC - shoesCost[r].OEBC)}</td>)}
                <td style={{ border: '1px solid #000', fontWeight: 'bold', textAlign: 'right' }}>{renderCell(calcRowTotal(budgetAllotment, 'OEBC') - calcRowTotal(t1Data.ncert, 'OEBC') - calcRowTotal(t1Data.samacheer, 'OEBC') - calcRowTotal(shoesCost, 'OEBC'))}</td>
                {regList.map(r => <td key={`b3_s_${r}`} style={{ border: '1px solid #000', textAlign: 'right' }}>{renderCell(budgetAllotment[r].SC - t1Data.ncert[r].SC - t1Data.samacheer[r].SC - shoesCost[r].SC)}</td>)}
                <td style={{ border: '1px solid #000', fontWeight: 'bold', textAlign: 'right' }}>{renderCell(calcRowTotal(budgetAllotment, 'SC') - calcRowTotal(t1Data.ncert, 'SC') - calcRowTotal(t1Data.samacheer, 'SC') - calcRowTotal(shoesCost, 'SC'))}</td>
                <td style={{ border: '1px solid #000', fontWeight: 'bold', textAlign: 'right' }}>{renderCell(calcFullTotal(budgetAllotment) - calcFullTotal(t1Data.ncert) - calcFullTotal(t1Data.samacheer) - calcFullTotal(shoesCost))}</td>
              </tr>

              <tr>
                <td style={{ border: '1px solid #000', fontWeight: 'bold' }}>SAMACHEER EXPOST</td>
                {regList.map(r => <td key={`sx_o_${r}`} style={{ border: '1px solid #000' }}><input className="excel-input" value={samacheerExpostCost[r].OEBC} onChange={e=>setSamacheerExpostCost(p=>({...p, [r]:{...p[r], OEBC:Number(e.target.value)}}))} /></td>)}
                <td style={{ border: '1px solid #000', fontWeight: 'bold', textAlign: 'right' }}>{renderCell(calcRowTotal(samacheerExpostCost, 'OEBC'))}</td>
                {regList.map(r => <td key={`sx_s_${r}`} style={{ border: '1px solid #000' }}><input className="excel-input" value={samacheerExpostCost[r].SC} onChange={e=>setSamacheerExpostCost(p=>({...p, [r]:{...p[r], SC:Number(e.target.value)}}))} /></td>)}
                <td style={{ border: '1px solid #000', fontWeight: 'bold', textAlign: 'right' }}>{renderCell(calcRowTotal(samacheerExpostCost, 'SC'))}</td>
                <td style={{ border: '1px solid #000', fontWeight: 'bold', textAlign: 'right' }}>{renderCell(calcFullTotal(samacheerExpostCost))}</td>
              </tr>

              <tr style={{ background: '#f8fafc' }}>
                <td style={{ border: '1px solid #000', fontWeight: 'bold' }}>BALANCE</td>
                {regList.map(r => <td key={`b4_o_${r}`} style={{ border: '1px solid #000', textAlign: 'right' }}>{renderCell(budgetAllotment[r].OEBC - t1Data.ncert[r].OEBC - t1Data.samacheer[r].OEBC - shoesCost[r].OEBC - samacheerExpostCost[r].OEBC)}</td>)}
                <td style={{ border: '1px solid #000', fontWeight: 'bold', textAlign: 'right' }}>{renderCell(calcRowTotal(budgetAllotment, 'OEBC') - calcRowTotal(t1Data.ncert, 'OEBC') - calcRowTotal(t1Data.samacheer, 'OEBC') - calcRowTotal(shoesCost, 'OEBC') - calcRowTotal(samacheerExpostCost, 'OEBC'))}</td>
                {regList.map(r => <td key={`b4_s_${r}`} style={{ border: '1px solid #000', textAlign: 'right' }}>{renderCell(budgetAllotment[r].SC - t1Data.ncert[r].SC - t1Data.samacheer[r].SC - shoesCost[r].SC - samacheerExpostCost[r].SC)}</td>)}
                <td style={{ border: '1px solid #000', fontWeight: 'bold', textAlign: 'right' }}>{renderCell(calcRowTotal(budgetAllotment, 'SC') - calcRowTotal(t1Data.ncert, 'SC') - calcRowTotal(t1Data.samacheer, 'SC') - calcRowTotal(shoesCost, 'SC') - calcRowTotal(samacheerExpostCost, 'SC'))}</td>
                <td style={{ border: '1px solid #000', fontWeight: 'bold', textAlign: 'right' }}>{renderCell(calcFullTotal(budgetAllotment) - calcFullTotal(t1Data.ncert) - calcFullTotal(t1Data.samacheer) - calcFullTotal(shoesCost) - calcFullTotal(samacheerExpostCost))}</td>
              </tr>

              <tr>
                <td style={{ border: '1px solid #000', fontWeight: 'bold' }}>UNIFORMS</td>
                {regList.map(r => <td key={`u_o_${r}`} style={{ border: '1px solid #000', textAlign: 'right' }}>{renderCell(t1Data.uniforms[r].OEBC)}</td>)}
                <td style={{ border: '1px solid #000', fontWeight: 'bold', textAlign: 'right' }}>{renderCell(calcRowTotal(t1Data.uniforms, 'OEBC'))}</td>
                {regList.map(r => <td key={`u_s_${r}`} style={{ border: '1px solid #000', textAlign: 'right' }}>{renderCell(t1Data.uniforms[r].SC)}</td>)}
                <td style={{ border: '1px solid #000', fontWeight: 'bold', textAlign: 'right' }}>{renderCell(calcRowTotal(t1Data.uniforms, 'SC'))}</td>
                <td style={{ border: '1px solid #000', fontWeight: 'bold', textAlign: 'right' }}>{renderCell(calcFullTotal(t1Data.uniforms))}</td>
              </tr>

              <tr>
                <td style={{ border: '1px solid #000', fontWeight: 'bold' }}>STITCHING CHARGES</td>
                {regList.map(r => <td key={`st_o_${r}`} style={{ border: '1px solid #000', textAlign: 'right' }}>{renderCell(t1Data.stitching[r].OEBC)}</td>)}
                <td style={{ border: '1px solid #000', fontWeight: 'bold', textAlign: 'right' }}>{renderCell(calcRowTotal(t1Data.stitching, 'OEBC'))}</td>
                {regList.map(r => <td key={`st_s_${r}`} style={{ border: '1px solid #000', textAlign: 'right' }}>{renderCell(t1Data.stitching[r].SC)}</td>)}
                <td style={{ border: '1px solid #000', fontWeight: 'bold', textAlign: 'right' }}>{renderCell(calcRowTotal(t1Data.stitching, 'SC'))}</td>
                <td style={{ border: '1px solid #000', fontWeight: 'bold', textAlign: 'right' }}>{renderCell(calcFullTotal(t1Data.stitching))}</td>
              </tr>
              
              <tr><td colSpan="12" style={{ border: '1px solid #000' }}>&nbsp;</td></tr>

              <tr style={{ background: '#e2e8f0' }}>
                <td style={{ border: '1px solid #000', fontWeight: 'bold' }}>EXPENDITURE INCURRED SO FAR</td>
                {regList.map(r => <td key={`te_o_${r}`} style={{ border: '1px solid #000', fontWeight: 'bold', textAlign: 'right' }}>{renderCell(t1Data.ncert[r].OEBC + t1Data.samacheer[r].OEBC + shoesCost[r].OEBC + samacheerExpostCost[r].OEBC + t1Data.uniforms[r].OEBC + t1Data.stitching[r].OEBC)}</td>)}
                <td style={{ border: '1px solid #000', fontWeight: 'bold', textAlign: 'right' }}>{renderCell(calcRowTotal(t1Data.ncert, 'OEBC') + calcRowTotal(t1Data.samacheer, 'OEBC') + calcRowTotal(shoesCost, 'OEBC') + calcRowTotal(samacheerExpostCost, 'OEBC') + calcRowTotal(t1Data.uniforms, 'OEBC') + calcRowTotal(t1Data.stitching, 'OEBC'))}</td>
                {regList.map(r => <td key={`te_s_${r}`} style={{ border: '1px solid #000', fontWeight: 'bold', textAlign: 'right' }}>{renderCell(t1Data.ncert[r].SC + t1Data.samacheer[r].SC + shoesCost[r].SC + samacheerExpostCost[r].SC + t1Data.uniforms[r].SC + t1Data.stitching[r].SC)}</td>)}
                <td style={{ border: '1px solid #000', fontWeight: 'bold', textAlign: 'right' }}>{renderCell(calcRowTotal(t1Data.ncert, 'SC') + calcRowTotal(t1Data.samacheer, 'SC') + calcRowTotal(shoesCost, 'SC') + calcRowTotal(samacheerExpostCost, 'SC') + calcRowTotal(t1Data.uniforms, 'SC') + calcRowTotal(t1Data.stitching, 'SC'))}</td>
                <td style={{ border: '1px solid #000', fontWeight: 'bold', textAlign: 'right' }}>{renderCell(calcFullTotal(t1Data.ncert) + calcFullTotal(t1Data.samacheer) + calcFullTotal(shoesCost) + calcFullTotal(samacheerExpostCost) + calcFullTotal(t1Data.uniforms) + calcFullTotal(t1Data.stitching))}</td>
              </tr>

              <tr style={{ background: '#f8fafc' }}>
                <td style={{ border: '1px solid #000', fontWeight: 'bold' }}>BALANCE</td>
                {regList.map(r => <td key={`fb5_o_${r}`} style={{ border: '1px solid #000', fontWeight: 'bold', textAlign: 'right' }}>{renderCell(budgetAllotment[r].OEBC - (t1Data.ncert[r].OEBC + t1Data.samacheer[r].OEBC + shoesCost[r].OEBC + samacheerExpostCost[r].OEBC + t1Data.uniforms[r].OEBC + t1Data.stitching[r].OEBC))}</td>)}
                <td style={{ border: '1px solid #000', fontWeight: 'bold', textAlign: 'right' }}>{renderCell(calcRowTotal(budgetAllotment, 'OEBC') - (calcRowTotal(t1Data.ncert, 'OEBC') + calcRowTotal(t1Data.samacheer, 'OEBC') + calcRowTotal(shoesCost, 'OEBC') + calcRowTotal(samacheerExpostCost, 'OEBC') + calcRowTotal(t1Data.uniforms, 'OEBC') + calcRowTotal(t1Data.stitching, 'OEBC')))}</td>
                {regList.map(r => <td key={`fb5_s_${r}`} style={{ border: '1px solid #000', fontWeight: 'bold', textAlign: 'right' }}>{renderCell(budgetAllotment[r].SC - (t1Data.ncert[r].SC + t1Data.samacheer[r].SC + shoesCost[r].SC + samacheerExpostCost[r].SC + t1Data.uniforms[r].SC + t1Data.stitching[r].SC))}</td>)}
                <td style={{ border: '1px solid #000', fontWeight: 'bold', textAlign: 'right' }}>{renderCell(calcRowTotal(budgetAllotment, 'SC') - (calcRowTotal(t1Data.ncert, 'SC') + calcRowTotal(t1Data.samacheer, 'SC') + calcRowTotal(shoesCost, 'SC') + calcRowTotal(samacheerExpostCost, 'SC') + calcRowTotal(t1Data.uniforms, 'SC') + calcRowTotal(t1Data.stitching, 'SC')))}</td>
                <td style={{ border: '1px solid #000', fontWeight: 'bold', textAlign: 'right' }}>{renderCell(calcFullTotal(budgetAllotment) - (calcFullTotal(t1Data.ncert) + calcFullTotal(t1Data.samacheer) + calcFullTotal(shoesCost) + calcFullTotal(samacheerExpostCost) + calcFullTotal(t1Data.uniforms) + calcFullTotal(t1Data.stitching)))}</td>
              </tr>
            </tbody>
          </table>
        </div>
      </div>

      {/* --- REQUIREMENT MATRICES --- */}
      <div className="card" style={{ padding: '16px' }}>
        <div className="controls-panel" style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '16px' }}>
          <h2 style={{ fontSize: '1.1rem', fontWeight: 'bold' }}>
            Requirement Details for {selectedRegionT2} Region (2026-27)
          </h2>
          <div style={{ display: 'flex', alignItems: 'center', gap: '8px' }}>
            <span style={{ fontSize: '0.85rem', fontWeight: 'bold' }}>Target Region:</span>
            <select className="select-filter" value={selectedRegionT2} onChange={e => setSelectedRegionT2(e.target.value)}>
              <option value="Puducherry">Puducherry</option>
              <option value="Karaikal">Karaikal</option>
              <option value="Mahe">Mahe</option>
              <option value="Yanam">Yanam</option>
            </select>
          </div>
        </div>

        {/* Tabs for matrices */}
        <div className="tabs-container" style={{ display: 'flex', gap: '8px', marginBottom: '16px' }}>
          <button className={`btn ${activeT2Tab === 'cloth' ? 'btn-primary' : 'btn-secondary'}`} onClick={() => setActiveT2Tab('cloth')}>Cloth Materials</button>
          <button className={`btn ${activeT2Tab === 'ncert' ? 'btn-primary' : 'btn-secondary'}`} onClick={() => setActiveT2Tab('ncert')}>NCERT Textbooks</button>
          <button className={`btn ${activeT2Tab === 'samacheer' ? 'btn-primary' : 'btn-secondary'}`} onClick={() => setActiveT2Tab('samacheer')}>Samacheer Textbooks</button>
          <button className={`btn ${activeT2Tab === 'notebook' ? 'btn-primary' : 'btn-secondary'}`} onClick={() => setActiveT2Tab('notebook')}>Notebooks</button>
        </div>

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
    </div>
  );
};

export default GovtAnnexureReport;
