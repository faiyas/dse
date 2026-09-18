import React, { useContext, useState, useEffect } from 'react';
import { Link, useNavigate } from 'react-router-dom';
import { AppContext } from '../../context/AppContext';
import { 
  calculateOverallSummary, 
  calculateRegionSummary, 
  calculateZoneSummary,
  calculateOverallTextbooks,
  calculateRegionTextbooks,
  formatCurrency 
} from '../../utils/calculations';
import { 
  Map, MapPin, School, Users, Shirt, Coins, BookOpen, BookMarked,
  LayoutDashboard, Layers, ArrowRight, TrendingUp, CheckCircle, AlertCircle,
  Database, RefreshCw
} from 'lucide-react';
import { 
  PieChart, Pie, BarChart, Bar, LineChart, Line, ScatterChart, Scatter, 
  XAxis, YAxis, CartesianGrid, Tooltip as RechartsTooltip, Legend, ResponsiveContainer, Cell, ZAxis 
} from 'recharts';

const COLORS = ['#0088FE', '#00C49F', '#FFBB28', '#FF8042', '#a855f7', '#ec4899', '#f43f5e', '#f59e0b', '#10b981', '#3b82f6'];

const CustomTooltip = ({ active, payload, label }) => {
  if (active && payload && payload.length) {
    return (
      <div style={{ background: '#fff', border: '1px solid #ccc', padding: '10px', borderRadius: '8px', boxShadow: '0 4px 6px rgba(0,0,0,0.1)' }}>
        <p style={{ margin: '0 0 5px 0', fontWeight: 'bold', fontSize: '14px' }}>{label || payload[0]?.payload?.name}</p>
        {payload.map((entry, index) => (
          <p key={index} style={{ margin: 0, color: entry.color, fontSize: '13px' }}>
            {entry.name}: {entry.name.includes('Cost') || entry.name.includes('₹') ? '₹' : ''}{entry.value?.toLocaleString(undefined, { maximumFractionDigits: 2 })}
          </p>
        ))}
      </div>
    );
  }
  return null;
};
import { api } from '../../services/endpoints';


const TextbookDashboard = ({ syllabus = 'NCERT' }) => {

  const { 
    regions, zones, schools, studentCounts, 
    uniformConfigurations, tailoringCosts, uniformItems,
    textbooks, textbookDistributions, classLevels, casteCategories,
    notebookItems, refreshData, allocatedBudgets
  } = useContext(AppContext);

  const navigate = useNavigate();

  const [dbStatus, setDbStatus] = useState(null);
  const [dbLoading, setDbLoading] = useState(false);
  const [seeding, setSeeding] = useState(false);
  const [seedLog, setSeedLog] = useState('');
  const [showLog, setShowLog] = useState(false);
  const [dbError, setDbError] = useState(null);
  const [selectedSchoolType, setSelectedSchoolType] = useState('ALL');

  const checkDbStatus = () => {
    setDbLoading(true);
    setDbError(null);
    api.fetchDatabaseStatus()
      .then(data => {
        setDbStatus(data);
        setDbLoading(false);
      })
      .catch(err => {
        setDbError(err.message || 'Failed to check database status');
        setDbLoading(false);
      });
  };

  useEffect(() => {
    checkDbStatus();
  }, []);

  const handleSeed = () => {
    setSeeding(true);
    setDbError(null);
    setSeedLog('');
    api.seedDatabase()
      .then(res => {
        if (res.status === 'success') {
          setSeedLog(res.log);
          setShowLog(true);
          checkDbStatus();
          refreshData();
        } else {
          setDbError(res.message || 'Seeding returned an error status.');
        }
          setSeeding(false);
      })
      .catch(err => {
        setDbError(err.message || 'Seeding failed.');
        setSeeding(false);
      });
  };

  const filteredSchools = selectedSchoolType === 'ALL'
    ? schools
    : schools.filter(s => s.schoolType === selectedSchoolType);
  const schoolIdsSet = new Set(filteredSchools.map(s => s.id));

  const filteredStudentCounts = studentCounts.filter(sc => schoolIdsSet.has(sc.schoolId));
  const filteredTextbookDistributions = textbookDistributions.filter(td => schoolIdsSet.has(td.schoolId));

  const overall = calculateOverallSummary(
    regions, zones, filteredSchools, filteredStudentCounts, 
    uniformConfigurations, tailoringCosts, uniformItems
  );
    const syllabusFilter = syllabus;
    const syllabusBooks = textbooks.filter(tb => tb.syllabus === syllabusFilter);
    const syllabusBookIds = new Set(syllabusBooks.map(b => b.id));
    const syllabusDists = filteredTextbookDistributions.filter(td => syllabusBookIds.has(td.textbookId));

    const syllabusSummary = calculateOverallTextbooks(
      regions, zones, filteredSchools, filteredStudentCounts, syllabusBooks, syllabusDists, casteCategories
    );

    const completionRate = syllabusSummary.totalTarget > 0 
      ? ((syllabusSummary.totalAvailable / syllabusSummary.totalTarget) * 100).toFixed(1)
      : '0.0';

    // Region-wise demand
    const regionDemand = regions.map(reg => {
      const report = calculateRegionTextbooks(reg, zones, filteredSchools, filteredStudentCounts, syllabusBooks, syllabusDists, casteCategories);
      return {
        id: reg.id,
        name: reg.name,
        target: report.totalTarget,
        distributed: report.totalDistributed,
        pending: report.totalPending
      };
    }).sort((a, b) => b.target - a.target);

    const maxRegionTarget = regionDemand.length > 0 ? Math.max(...regionDemand.map(r => r.target), 1) : 1;

    // Top distributed book titles
    const topBooks = syllabusSummary.books
      .sort((a, b) => b.distributedTotal - a.distributedTotal)
      .slice(0, 5)
      .filter(b => b.distributedTotal > 0);

    const maxBookDistributed = topBooks.length > 0 ? Math.max(...topBooks.map(b => b.distributedTotal), 1) : 1;

    // Class level progress
    const classProgress = classLevels.map(classLvl => {
      const classId = classLvl.name;
      const classBooks = syllabusBooks.filter(tb => tb.classId === classId);
      const classBookIdsForLvl = new Set(classBooks.map(b => b.id));
      const classDists = syllabusDists.filter(td => classBookIdsForLvl.has(td.textbookId));

      const report = calculateOverallTextbooks(regions, zones, filteredSchools, filteredStudentCounts, classBooks, classDists, casteCategories);
      return {
        className: classId,
        target: report.totalTarget,
        distributed: report.totalDistributed,
        percentage: report.totalTarget > 0 ? ((report.totalAvailable / report.totalTarget) * 100).toFixed(1) : '0.0'
      };
    }).filter(c => c.target > 0);

    const maxClassTarget = classProgress.length > 0 ? Math.max(...classProgress.map(c => c.target), 1) : 1;

    return (
      <div className="page-fade-in">
        <div className="page-header" style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', flexWrap: 'wrap', gap: '16px', marginBottom: '24px' }}>
          <div className="page-title-group">
            <h1>{syllabusFilter} Textbooks Dashboard</h1>
            <p>Warehouse inventory tracking and zonal textbook distribution analytics.</p>
          </div>

          <div style={{ display: 'flex', gap: '4px', alignItems: 'center', background: '#f8fafc', padding: '4px', borderRadius: '8px', border: '1px solid var(--border-color)' }}>
            
              <select 
                value={syllabus === 'NCERT' ? 'ncert' : 'samacheer'}
                onChange={e => {
                  const val = e.target.value;
                  if (val === 'admin') navigate('/admin/dashboard');
                  else if (val === 'students') navigate('/students/dashboard');
                  else if (val === 'uniform') navigate('/uniform/dashboard');
                  else if (val === 'ncert') navigate('/textbooks/ncert/dashboard');
                  else if (val === 'samacheer') navigate('/textbooks/samacheer/dashboard');
                  else if (val === 'cursive') navigate('/notebooks/ncert/dashboard');
                  else if (val === 'exercise') navigate('/notebooks/samacheer/dashboard');
                }}
                style={{ padding: '6px 14px', fontSize: '0.8rem', borderRadius: '6px', border: '1px solid var(--border-color)', background: '#fff', color: 'var(--text-main)', fontWeight: '600', cursor: 'pointer', marginRight: '8px' }}
              >
                <option value="admin">System Overview</option>
                <option value="students">Student Statistics</option>
                <option value="uniform">Uniform & Tailoring</option>
                <option value="ncert">NCERT Textbooks</option>
                <option value="samacheer">Samacheer Textbooks</option>
                <option value="cursive">Cursive Notebooks</option>
                <option value="exercise">Exercise Notebooks</option>
              </select>
            <button 
              onClick={() => setSelectedSchoolType('ALL')}
              style={{ padding: '6px 14px', fontSize: '0.8rem', borderRadius: '6px', border: 'none', background: selectedSchoolType === 'ALL' ? '#3b82f6' : 'transparent', color: selectedSchoolType === 'ALL' ? '#fff' : 'var(--text-muted)', fontWeight: '600', cursor: 'pointer' }}
            >
              All Schools
            </button>
            <button 
              onClick={() => setSelectedSchoolType('GOVT')}
              style={{ padding: '6px 14px', fontSize: '0.8rem', borderRadius: '6px', border: 'none', background: selectedSchoolType === 'GOVT' ? '#3b82f6' : 'transparent', color: selectedSchoolType === 'GOVT' ? '#fff' : 'var(--text-muted)', fontWeight: '600', cursor: 'pointer' }}
            >
              Government
            </button>
            <button 
              onClick={() => setSelectedSchoolType('AIDED')}
              style={{ padding: '6px 14px', fontSize: '0.8rem', borderRadius: '6px', border: 'none', background: selectedSchoolType === 'AIDED' ? '#3b82f6' : 'transparent', color: selectedSchoolType === 'AIDED' ? '#fff' : 'var(--text-muted)', fontWeight: '600', cursor: 'pointer' }}
            >
              Aided
            </button>
          </div>
        </div>

        {/* KPI Cards */}
        <div className="kpi-grid">
          <div className="kpi-card">
            <div>
              <div className="kpi-label">Catalog Titles</div>
              <div className="kpi-val">{syllabusBooks.length} Books</div>
              <div style={{ fontSize: '0.75rem', color: 'var(--text-muted)', marginTop: '4px' }}>
                Active curriculum database
              </div>
            </div>
            <div className="kpi-icon-wrapper primary" style={{ color: '#6366f1', background: 'rgba(99, 102, 241, 0.08)' }}>
              <BookOpen size={24} />
            </div>
          </div>

          <div className="kpi-card">
            <div>
              <div className="kpi-label">Warehouse Stock Received</div>
              <div className="kpi-val">{syllabusSummary.totalStock.toLocaleString()}</div>
              <div style={{ fontSize: '0.75rem', color: 'var(--primary)', fontWeight: '600', marginTop: '4px' }}>
                Value: {formatCurrency(syllabusSummary.totalStockCost)}
              </div>
            </div>
            <div className="kpi-icon-wrapper primary" style={{ color: '#0d9488', background: 'rgba(13, 148, 136, 0.08)' }}>
              <Layers size={24} />
            </div>
          </div>

          <div className="kpi-card">
            <div>
              <div className="kpi-label">Old Stock (Previous Year)</div>
              <div className="kpi-val">{syllabusSummary.totalOldStock.toLocaleString()}</div>
              <div style={{ fontSize: '0.75rem', color: 'var(--primary)', fontWeight: '600', marginTop: '4px' }}>
                Value: {formatCurrency(syllabusSummary.totalOldStockCost)}
              </div>
            </div>
            <div className="kpi-icon-wrapper primary" style={{ color: '#f59e0b', background: 'rgba(245, 158, 11, 0.08)' }}>
              <BookOpen size={24} />
            </div>
          </div>

          <div className="kpi-card">
            <div>
              <div className="kpi-label">Distributed to Schools</div>
              <div className="kpi-val">{syllabusSummary.totalDistributed.toLocaleString()}</div>
              <div style={{ fontSize: '0.75rem', color: 'var(--text-muted)', fontWeight: '600', marginTop: '4px' }}>
                SC: {syllabusSummary.totalScDistributed?.toLocaleString() || 0} | OEBC: {syllabusSummary.totalOebcDistributed?.toLocaleString() || 0}
              </div>
              <div style={{ fontSize: '0.75rem', color: 'var(--accent-teal)', fontWeight: '600', marginTop: '4px' }}>
                Value: {formatCurrency(syllabusSummary.totalDistributedCost)}
              </div>
            </div>
            <div className="kpi-icon-wrapper teal" style={{ color: '#10b981', background: 'rgba(16, 185, 129, 0.08)' }}>
              <CheckCircle size={24} />
            </div>
          </div>

          <div className="kpi-card">
            <div>
              <div className="kpi-label">Live Stock Available</div>
              <div className="kpi-val" style={{ color: 'var(--primary)' }}>{(syllabusSummary.totalStock - syllabusSummary.totalDistributed).toLocaleString()}</div>
              <div style={{ fontSize: '0.75rem', color: 'var(--primary)', fontWeight: '600', marginTop: '4px' }}>
                Value: {formatCurrency(syllabusSummary.totalStockCost - syllabusSummary.totalDistributedCost)}
              </div>
            </div>
            <div className="kpi-icon-wrapper primary">
              <School size={24} />
            </div>
          </div>

          <div className="kpi-card">
            <div>
              <div className="kpi-label">Net Required Copies</div>
              <div className="kpi-val">{syllabusSummary.totalTarget.toLocaleString()}</div>
              <div style={{ fontSize: '0.75rem', color: 'var(--accent-amber)', fontWeight: '600', marginTop: '4px' }}>
                Value: {formatCurrency(syllabusSummary.totalTargetCost)}
              </div>
            </div>
            <div className="kpi-icon-wrapper amber" style={{ color: '#d97706', background: 'rgba(217, 119, 6, 0.08)' }}>
              <AlertCircle size={24} />
            </div>
          </div>

          <div className="kpi-card">
            <div>
              <div className="kpi-label">Completion Progress</div>
              <div className="kpi-val" style={{ color: parseFloat(completionRate) >= 90 ? '#10b981' : '#f59e0b' }}>{completionRate}%</div>
              <div style={{ fontSize: '0.75rem', color: 'var(--text-muted)', marginTop: '4px' }}>
                Pending: {syllabusSummary.totalPending.toLocaleString()} ({formatCurrency(syllabusSummary.totalPendingCost)})
              </div>
            </div>
            <div className="kpi-icon-wrapper rose" style={{ color: '#e11d48', background: 'rgba(225, 29, 72, 0.08)' }}>
              <TrendingUp size={24} />
            </div>
          </div>

          <div className="kpi-card" style={{ gridColumn: 'span 2' }}>
            <div>
              <div className="kpi-label">Grand Total Required Cost</div>
              <div className="kpi-val" style={{ color: 'var(--accent-rose)', fontWeight: '800' }}>{formatCurrency(syllabusSummary.totalTargetCost)}</div>
              <div style={{ fontSize: '0.8rem', color: 'var(--text-muted)', marginTop: '4px' }}>
                Roundoffed Cost: {formatCurrency(Math.round(syllabusSummary.totalTargetCost))}
              </div>
            </div>
            <div className="kpi-icon-wrapper rose">
              <Coins size={24} />
            </div>
          </div>

          <div className="kpi-card" style={{ gridColumn: 'span 2' }}>
            <div>
              <div className="kpi-label">Net New Purchase Cost Needed</div>
              <div className="kpi-val" style={{ color: 'var(--primary)', fontWeight: '800' }}>{formatCurrency(syllabusSummary.totalNetRequirementCost)}</div>
              <div style={{ fontSize: '0.8rem', color: 'var(--text-muted)', marginTop: '4px' }}>
                Roundoffed Cost: {formatCurrency(Math.round(syllabusSummary.totalNetRequirementCost))}
              </div>
              <div style={{ fontSize: '0.75rem', color: 'var(--accent-teal)', marginTop: '4px', fontWeight: '500' }}>
                * Accounts for leftover old stock
              </div>
            </div>
            <div className="kpi-icon-wrapper primary" style={{ background: 'rgba(37, 99, 235, 0.08)' }}>
              <Coins size={24} />
            </div>
          </div>

          <div className="kpi-card" style={{ gridColumn: 'span 2' }}>
            <div>
              <div className="kpi-label">Allocated Budget</div>
              <div className="kpi-val" style={{ color: 'var(--primary)', fontWeight: '800' }}>
                {formatCurrency(syllabus === 'NCERT' ? (allocatedBudgets?.ncertBooks || 0) : (allocatedBudgets?.samacheerBooks || 0))}
              </div>
            </div>
            <div className="kpi-icon-wrapper primary">
              <Database size={24} />
            </div>
          </div>

          <div className="kpi-card" style={{ gridColumn: 'span 2' }}>
            <div>
              <div className="kpi-label">Remaining Balance</div>
              <div className="kpi-val" style={{ color: ((syllabus === 'NCERT' ? (allocatedBudgets?.ncertBooks || 0) : (allocatedBudgets?.samacheerBooks || 0)) - syllabusSummary.totalNetRequirementCost) >= 0 ? '#10b981' : '#e11d48', fontWeight: '800' }}>
                {formatCurrency((syllabus === 'NCERT' ? (allocatedBudgets?.ncertBooks || 0) : (allocatedBudgets?.samacheerBooks || 0)) - syllabusSummary.totalNetRequirementCost)}
              </div>
            </div>
            <div className="kpi-icon-wrapper teal" style={{ background: 'rgba(16, 185, 129, 0.1)', color: '#10b981' }}>
              <Coins size={24} />
            </div>
          </div>
        </div>

        {/* Visual Analytics Row 1 */}
        <div className="chart-container-flex">
          {/* Region textbook requirement */}
          <div className="card">
            <h2 className="card-title"><Map size={18} /> Region-wise Textbook Demand</h2>
            <div className="bar-chart-custom">
              {regionDemand.length === 0 ? (
                <div className="empty-state">No textbook demand calculated yet</div>
              ) : (
                regionDemand.map(reg => {
                  const widthPct = Math.min((reg.target / maxRegionTarget) * 100, 100);
                  return (
                    <div key={reg.id || reg.name} className="bar-chart-row">
                      <div className="bar-chart-label" title={reg.name}>{reg.name}</div>
                      <div className="bar-chart-track">
                        <div className="bar-chart-fill" style={{ width: `${widthPct}%`, background: 'linear-gradient(to right, #6366f1, #4f46e5)' }}></div>
                      </div>
                      <div className="bar-chart-val">{reg.target.toLocaleString()}</div>
                    </div>
                  );
                })
              )}
            </div>
          </div>

          {/* Class-wise requirements */}
          <div className="card">
            <h2 className="card-title"><Layers size={18} /> Class-wise Delivery Progress</h2>
            <div className="bar-chart-custom">
              {classProgress.length === 0 ? (
                <div className="empty-state">No class progress logs found</div>
              ) : (
                classProgress.slice(0, 7).map(c => {
                  const widthPct = Math.min((c.target / maxClassTarget) * 100, 100);
                  return (
                    <div key={c.className} className="bar-chart-row">
                      <div className="bar-chart-label">{c.className}</div>
                      <div className="bar-chart-track">
                        <div className="bar-chart-fill" style={{ width: `${widthPct}%`, background: 'linear-gradient(to right, #14b8a6, #0d9488)' }}></div>
                      </div>
                      <div className="bar-chart-val">{c.distributed.toLocaleString()} / {c.target.toLocaleString()} ({c.percentage}%)</div>
                    </div>
                  );
                })
              )}
            </div>
          </div>
        </div>

        {/* Visual Analytics Row 2 */}
        {topBooks.length > 0 && (
          <div className="card" style={{ marginTop: '24px' }}>
            <h2 className="card-title"><BookOpen size={18} /> Top Distributed Book Titles</h2>
            <div className="bar-chart-custom">
              {topBooks.map(b => {
                const widthPct = Math.min((b.distributedTotal / maxBookDistributed) * 100, 100);
                return (
                  <div key={b.id} className="bar-chart-row">
                    <div className="bar-chart-label" title={b.name} style={{ width: '220px', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{b.name}</div>
                    <div className="bar-chart-track">
                      <div className="bar-chart-fill" style={{ width: `${widthPct}%`, background: 'linear-gradient(to right, #fbbf24, #d97706)' }}></div>
                    </div>
                    <div className="bar-chart-val">{b.distributedTotal.toLocaleString()} copies</div>
                  </div>
                );
              })}
            </div>
          </div>
        )}
      </div>
    );
};

export default TextbookDashboard;
