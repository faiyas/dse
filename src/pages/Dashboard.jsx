import React, { useContext, useState, useEffect } from 'react';
import { Link } from 'react-router-dom';
import { AppContext } from '../context/AppContext';
import { 
  calculateOverallSummary, 
  calculateRegionSummary, 
  calculateZoneSummary,
  calculateOverallTextbooks,
  calculateRegionTextbooks,
  formatCurrency 
} from '../utils/calculations';
import { 
  Map, MapPin, School, Users, Shirt, Coins, BookOpen, 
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
import { api } from '../services/endpoints';

const Dashboard = ({ type = 'admin' }) => {
  const { 
    regions, zones, schools, studentCounts, 
    uniformConfigurations, tailoringCosts, uniformItems,
    textbooks, textbookDistributions, classLevels, casteCategories,
    notebookItems, refreshData, allocatedBudgets
  } = useContext(AppContext);

  const [dbStatus, setDbStatus] = useState(null);
  const [dbLoading, setDbLoading] = useState(false);
  const [seeding, setSeeding] = useState(false);
  const [seedLog, setSeedLog] = useState('');
  const [showLog, setShowLog] = useState(false);
  const [dbError, setDbError] = useState(null);
  const [selectedSchoolType, setSelectedSchoolType] = useState('ALL'); // 'ALL', 'GOVT', 'AIDED'
  const [dashboardView, setDashboardView] = useState(type);

  useEffect(() => {
    setDashboardView(type);
  }, [type]);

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
    if (type === 'admin') {
      checkDbStatus();
    }
  }, [type]);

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


  // Filter helper variables based on selected school type
  const filteredSchools = selectedSchoolType === 'ALL'
    ? schools
    : schools.filter(s => s.schoolType === selectedSchoolType);
  const schoolIdsSet = new Set(filteredSchools.map(s => s.id));

  const filteredStudentCounts = studentCounts.filter(sc => schoolIdsSet.has(sc.schoolId));
  const filteredTextbookDistributions = textbookDistributions.filter(td => schoolIdsSet.has(td.schoolId));

  // 1. Overall calculations (for Admin / Uniform tabs)
  const overall = calculateOverallSummary(
    regions, zones, filteredSchools, filteredStudentCounts, 
    uniformConfigurations, tailoringCosts, uniformItems
  );

  // 2. Specialized Calculations based on view
  if (dashboardView === 'admin') {
    // NCERT vs Samacheer split
    const ncertCount = textbooks.filter(tb => tb.syllabus === 'NCERT').length;
    const samacheerCount = textbooks.filter(tb => tb.syllabus === 'Samacheer').length;
    const notebookCount = (notebookItems || []).filter(nb => nb.status !== 'Inactive').length;

    // Students by Region data
    const regionData = regions.map(reg => {
      const summary = calculateRegionSummary(
        reg, zones, filteredSchools, filteredStudentCounts, 
        uniformConfigurations, tailoringCosts, uniformItems
      );
      return {
        id: reg.id,
        name: reg.name,
        students: summary.students
      };
    }).sort((a, b) => b.students - a.students);

    const maxRegionStudents = regionData.length > 0 ? Math.max(...regionData.map(r => r.students), 1) : 1;

    // Students by Zone data (Top 5)
    const zoneData = zones.map(zn => {
      const summary = calculateZoneSummary(
        zn, filteredSchools, filteredStudentCounts, 
        uniformConfigurations, tailoringCosts, uniformItems
      );
      return {
        id: zn.id,
        name: zn.name,
        students: summary.students
      };
    }).sort((a, b) => b.students - a.students).slice(0, 5);

    const maxZoneStudents = zoneData.length > 0 ? Math.max(...zoneData.map(z => z.students), 1) : 1;

    // Gender Percentages
    const totalStudents = overall.students || 1;
    const boysPct = ((overall.boys / totalStudents) * 100).toFixed(1);
    const girlsPct = ((overall.girls / totalStudents) * 100).toFixed(1);

    return (
      <div className="page-fade-in">
        <div className="page-header" style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', flexWrap: 'wrap', gap: '16px', marginBottom: '24px' }}>
          <div className="page-title-group">
            <h1>System Overview Dashboard</h1>
            <p>High-level analytics and quick workspace navigation hub.</p>
          </div>
          
          <div style={{ display: 'flex', gap: '4px', alignItems: 'center', background: '#f8fafc', padding: '4px', borderRadius: '8px', border: '1px solid var(--border-color)' }}>
            {type === 'admin' && (
              <select 
                value={dashboardView} 
                onChange={e => setDashboardView(e.target.value)}
                style={{ padding: '6px 14px', fontSize: '0.8rem', borderRadius: '6px', border: '1px solid var(--border-color)', background: '#fff', color: 'var(--text-main)', fontWeight: '600', cursor: 'pointer', marginRight: '8px' }}
              >
                <option value="admin">System Overview</option>
                <option value="students">Student Statistics</option>
                <option value="uniform">Uniform & Tailoring</option>
                <option value="ncert">NCERT Textbooks</option>
                <option value="samacheer">Samacheer Textbooks</option>
              </select>
            )}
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



        {/* Workspace Quick Links */}
        <h2 style={{ fontSize: '1.15rem', fontWeight: '700', marginBottom: '16px', display: 'flex', alignItems: 'center', gap: '8px', color: 'var(--text-main)' }}>
          <TrendingUp size={18} style={{ color: 'var(--primary)' }} />
          <span>Quick Access Workspaces</span>
        </h2>
        
        <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(320px, 1fr))', gap: '20px', marginBottom: '32px' }}>
          <Link to="/uniform/dashboard" className="portal-card light-theme" style={{ display: 'flex', gap: '16px', textDecoration: 'none', border: '1px solid var(--border-color)', transition: 'all 0.2s' }}>
            <div className="portal-card-icon uniform-theme" style={{ display: 'flex', alignItems: 'center', justifyContent: 'center', width: '48px', height: '48px', borderRadius: '12px', background: 'var(--primary-light)', color: 'var(--primary)' }}>
              <Shirt size={26} />
            </div>
            <div style={{ flex: 1 }}>
              <h3 style={{ fontSize: '1.1rem', fontWeight: '700', color: 'var(--text-main)', marginBottom: '4px' }}>Uniform Dashboard</h3>
              <p style={{ fontSize: '0.825rem', color: 'var(--text-muted)', lineHeight: '1.4', marginBottom: '0' }}>Track cloth meters demand, tailoring costs, and region-wise configurations.</p>
            </div>
          </Link>

          <Link to="/textbooks/ncert/dashboard" className="portal-card light-theme" style={{ display: 'flex', gap: '16px', textDecoration: 'none', border: '1px solid var(--border-color)', transition: 'all 0.2s' }}>
            <div className="portal-card-icon textbooks-theme" style={{ display: 'flex', alignItems: 'center', justifyContent: 'center', width: '48px', height: '48px', borderRadius: '12px', background: 'rgba(99, 102, 241, 0.1)', color: '#6366f1' }}>
              <BookOpen size={26} />
            </div>
            <div style={{ flex: 1 }}>
              <h3 style={{ fontSize: '1.1rem', fontWeight: '700', color: 'var(--text-main)', marginBottom: '4px' }}>NCERT Books Dashboard</h3>
              <p style={{ fontSize: '0.825rem', color: 'var(--text-muted)', lineHeight: '1.4', marginBottom: '0' }}>Manage central warehouse stock levels, distributions, and net school delivery targets.</p>
            </div>
          </Link>

          <Link to="/textbooks/samacheer/dashboard" className="portal-card light-theme" style={{ display: 'flex', gap: '16px', textDecoration: 'none', border: '1px solid var(--border-color)', transition: 'all 0.2s' }}>
            <div className="portal-card-icon admin-theme" style={{ display: 'flex', alignItems: 'center', justifyContent: 'center', width: '48px', height: '48px', borderRadius: '12px', background: 'rgba(13, 148, 136, 0.1)', color: '#0d9488' }}>
              <Layers size={26} />
            </div>
            <div style={{ flex: 1 }}>
              <h3 style={{ fontSize: '1.1rem', fontWeight: '700', color: 'var(--text-main)', marginBottom: '4px' }}>Samacheer Books Dashboard</h3>
              <p style={{ fontSize: '0.825rem', color: 'var(--text-muted)', lineHeight: '1.4', marginBottom: '0' }}>Track State Board Samacheer Kalvi books database logs and delivery status reports.</p>
            </div>
          </Link>
        </div>

        {/* KPI Cards */}
        <div className="kpi-grid">
          <div className="kpi-card">
            <div>
              <div className="kpi-label">Total Regions</div>
              <div className="kpi-val">{overall.regionsCount}</div>
            </div>
            <div className="kpi-icon-wrapper primary">
              <Map size={24} />
            </div>
          </div>

          <div className="kpi-card">
            <div>
              <div className="kpi-label">Total Zones</div>
              <div className="kpi-val">{overall.zonesCount}</div>
            </div>
            <div className="kpi-icon-wrapper primary">
              <MapPin size={24} />
            </div>
          </div>

          <div className="kpi-card">
            <div>
              <div className="kpi-label">Total Schools</div>
              <div className="kpi-val">{overall.schoolsCount}</div>
            </div>
            <div className="kpi-icon-wrapper primary">
              <School size={24} />
            </div>
          </div>

          <div className="kpi-card">
            <div>
              <div className="kpi-label">Total Students</div>
              <div className="kpi-val">{overall.students.toLocaleString()}</div>
            </div>
            <div className="kpi-icon-wrapper teal">
              <Users size={24} />
            </div>
          </div>

          <div className="kpi-card">
            <div>
              <div className="kpi-label">NCERT Titles</div>
              <div className="kpi-val">{ncertCount} Books</div>
            </div>
            <div className="kpi-icon-wrapper primary" style={{ color: '#6366f1', background: 'rgba(99, 102, 241, 0.08)' }}>
              <BookOpen size={24} />
            </div>
          </div>

          <div className="kpi-card">
            <div>
              <div className="kpi-label">Samacheer Titles</div>
              <div className="kpi-val">{samacheerCount} Books</div>
            </div>
            <div className="kpi-icon-wrapper teal" style={{ color: '#0d9488', background: 'rgba(13, 148, 136, 0.08)' }}>
              <Layers size={24} />
            </div>
          </div>

          <div className="kpi-card">
            <div>
              <div className="kpi-label">Notebook Types</div>
              <div className="kpi-val">{notebookCount} Types</div>
            </div>
            <div className="kpi-icon-wrapper" style={{ color: '#059669', background: 'rgba(5, 150, 105, 0.08)' }}>
              <BookOpen size={24} />
            </div>
          </div>
        </div>

        {/* Visual Analytics Row 1 */}
        <div className="chart-container-flex">
          {/* Region Breakdown */}
          <div className="card">
            <h2 className="card-title"><Map size={18} /> Students by Region</h2>
            <div className="bar-chart-custom">
              {regionData.length === 0 ? (
                <div className="empty-state">No student data recorded yet</div>
              ) : (
                regionData.map(reg => {
                  const widthPct = Math.min((reg.students / maxRegionStudents) * 100, 100);
                  return (
                    <div key={reg.id || reg.name} className="bar-chart-row">
                      <div className="bar-chart-label" title={reg.name}>{reg.name}</div>
                      <div className="bar-chart-track">
                        <div className="bar-chart-fill" style={{ width: `${widthPct}%` }}></div>
                      </div>
                      <div className="bar-chart-val">{reg.students.toLocaleString()}</div>
                    </div>
                  );
                })
              )}
            </div>
          </div>

          {/* Gender Ratio */}
          <div className="card">
            <h2 className="card-title"><Users size={18} /> Boys vs Girls Split</h2>
            {overall.students === 0 ? (
              <div className="empty-state">No student data recorded yet</div>
            ) : (
              <div>
                <div className="gender-ring-wrapper">
                  <div className="gender-box">
                    <span style={{ fontSize: '2rem', fontWeight: '800', color: '#2563eb' }}>{boysPct}%</span>
                    <div style={{ display: 'flex', alignItems: 'center', gap: '6px' }}>
                      <div className="gender-indicator boys"></div>
                      <span style={{ color: 'var(--text-muted)', fontSize: '0.85rem' }}>Boys ({overall.boys.toLocaleString()})</span>
                    </div>
                  </div>
                  <div style={{ height: '60px', width: '1px', backgroundColor: 'var(--border-color)' }}></div>
                  <div className="gender-box">
                    <span style={{ fontSize: '2rem', fontWeight: '800', color: '#db2777' }}>{girlsPct}%</span>
                    <div style={{ display: 'flex', alignItems: 'center', gap: '6px' }}>
                      <div className="gender-indicator girls"></div>
                      <span style={{ color: 'var(--text-muted)', fontSize: '0.85rem' }}>Girls ({overall.girls.toLocaleString()})</span>
                    </div>
                  </div>
                </div>
                
                <div style={{
                  height: '12px',
                  width: '100%',
                  backgroundColor: 'rgba(0,0,0,0.05)',
                  borderRadius: '6px',
                  display: 'flex',
                  overflow: 'hidden',
                  marginTop: '16px'
                }}>
                  <div style={{ width: `${boysPct}%`, backgroundColor: '#2563eb' }}></div>
                  <div style={{ width: `${girlsPct}%`, backgroundColor: '#db2777' }}></div>
                </div>
              </div>
            )}
          </div>
        </div>

        {/* Visual Analytics Row 2 */}
        <div className="chart-container-flex">
          {/* Students by Zone (Top 5) */}
          <div className="card" style={{ flex: '1 1 100%' }}>
            <h2 className="card-title"><MapPin size={18} /> Top Zonal Distribution (Students)</h2>
            <div className="bar-chart-custom">
              {zoneData.length === 0 ? (
                <div className="empty-state">No student data recorded yet</div>
              ) : (
                zoneData.map(zn => {
                  const widthPct = Math.min((zn.students / maxZoneStudents) * 100, 100);
                  return (
                    <div key={zn.id || zn.name} className="bar-chart-row">
                      <div className="bar-chart-label" title={zn.name}>{zn.name}</div>
                      <div className="bar-chart-track">
                        <div className="bar-chart-fill" style={{ width: `${widthPct}%`, background: 'linear-gradient(to right, var(--accent-teal), #0f766e)' }}></div>
                      </div>
                      <div className="bar-chart-val">{zn.students.toLocaleString()}</div>
                    </div>
                  );
                })
              )}
            </div>
          </div>
        </div>
      </div>
    );
  }

  if (dashboardView === 'uniform') {
    // Uniform Item Requirements (items with > 0 meters)
    const itemReqs = Object.values(overall.itemBreakdown)
      .filter(item => item.meter > 0)
      .sort((a, b) => b.meter - a.meter);

    const maxItemMeter = itemReqs.length > 0 ? Math.max(...itemReqs.map(i => i.meter), 1) : 1;

    // Tailoring Costs by Item (items with > 0 cost)
    const itemCosts = Object.values(overall.itemBreakdown)
      .filter(item => item.cost > 0)
      .sort((a, b) => b.cost - a.cost);

    const maxItemCost = itemCosts.length > 0 ? Math.max(...itemCosts.map(i => i.cost), 1) : 1;

    // Region summary for Uniforms
    const regionData = regions.map(reg => {
      const summary = calculateRegionSummary(
        reg, zones, filteredSchools, filteredStudentCounts, 
        uniformConfigurations, tailoringCosts, uniformItems
      );
      return {
        id: reg.id,
        name: reg.name,
        cloth: summary.totalClothMeter,
        cost: summary.totalTailoringCost,
        students: summary.students
      };
    }).sort((a, b) => b.cost - a.cost);

    const maxRegionCost = regionData.length > 0 ? Math.max(...regionData.map(r => r.cost), 1) : 1;

    return (
      <div className="page-fade-in">
        <div className="page-header" style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', flexWrap: 'wrap', gap: '16px', marginBottom: '24px' }}>
          <div className="page-title-group">
            <h1>Uniform Management Dashboard</h1>
            <p>Detailed analytics for cloth materials demand and stitching tailoring allocations.</p>
          </div>

          <div style={{ display: 'flex', gap: '4px', alignItems: 'center', background: '#f8fafc', padding: '4px', borderRadius: '8px', border: '1px solid var(--border-color)' }}>
            {type === 'admin' && (
              <select 
                value={dashboardView} 
                onChange={e => setDashboardView(e.target.value)}
                style={{ padding: '6px 14px', fontSize: '0.8rem', borderRadius: '6px', border: '1px solid var(--border-color)', background: '#fff', color: 'var(--text-main)', fontWeight: '600', cursor: 'pointer', marginRight: '8px' }}
              >
                <option value="admin">System Overview</option>
                <option value="students">Student Statistics</option>
                <option value="uniform">Uniform & Tailoring</option>
                <option value="ncert">NCERT Textbooks</option>
                <option value="samacheer">Samacheer Textbooks</option>
              </select>
            )}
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
              <div className="kpi-label">Students Benefitted</div>
              <div className="kpi-val">{overall.students.toLocaleString()}</div>
            </div>
            <div className="kpi-icon-wrapper primary">
              <Users size={24} />
            </div>
          </div>

          <div className="kpi-card">
            <div>
              <div className="kpi-label">Total Boys</div>
              <div className="kpi-val">{overall.boys.toLocaleString()}</div>
            </div>
            <div className="kpi-icon-wrapper primary" style={{ color: '#2563eb', background: 'rgba(37, 99, 235, 0.08)' }}>
              <Users size={24} />
            </div>
          </div>

          <div className="kpi-card">
            <div>
              <div className="kpi-label">Total Girls</div>
              <div className="kpi-val">{overall.girls.toLocaleString()}</div>
            </div>
            <div className="kpi-icon-wrapper primary" style={{ color: '#db2777', background: 'rgba(219, 39, 119, 0.08)' }}>
              <Users size={24} />
            </div>
          </div>

          <div className="kpi-card">
            <div>
              <div className="kpi-label">Total Required Cloth</div>
              <div className="kpi-val">{overall.totalClothMeter.toFixed(2)} M</div>
            </div>
            <div className="kpi-icon-wrapper amber">
              <Shirt size={24} />
            </div>
          </div>

          <div className="kpi-card" style={{ gridColumn: 'span 2' }}>
            <div>
              <div className="kpi-label">Grand Total Tailoring Cost</div>
              <div className="kpi-val" style={{ color: 'var(--accent-rose)', fontWeight: '800' }}>{formatCurrency(overall.totalTailoringCost)}</div>
            </div>
            <div className="kpi-icon-wrapper rose">
              <Coins size={24} />
            </div>
          </div>

          <div className="kpi-card" style={{ gridColumn: 'span 2' }}>
            <div>
              <div className="kpi-label">Allocated Budget</div>
              <div className="kpi-val" style={{ color: 'var(--primary)', fontWeight: '800' }}>{formatCurrency(allocatedBudgets?.uniform || 0)}</div>
            </div>
            <div className="kpi-icon-wrapper primary">
              <Database size={24} />
            </div>
          </div>

          <div className="kpi-card" style={{ gridColumn: 'span 2' }}>
            <div>
              <div className="kpi-label">Remaining Balance</div>
              <div className="kpi-val" style={{ color: ((allocatedBudgets?.uniform || 0) - overall.totalTailoringCost) >= 0 ? '#10b981' : '#e11d48', fontWeight: '800' }}>
                {formatCurrency((allocatedBudgets?.uniform || 0) - overall.totalTailoringCost)}
              </div>
            </div>
            <div className="kpi-icon-wrapper teal" style={{ background: 'rgba(16, 185, 129, 0.1)', color: '#10b981' }}>
              <Coins size={24} />
            </div>
          </div>
        </div>

        {/* Advanced Recharts Visual Analytics */}
        <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(400px, 1fr))', gap: '24px', marginTop: '24px' }}>
          
          {/* 1. Bar Chart: Cloth Requirements */}
          <div className="card" style={{ padding: '24px' }}>
            <h2 className="card-title" style={{ marginBottom: '20px' }}><Shirt size={18} /> Cloth Requirements by Item</h2>
            <div style={{ width: '100%', height: 300 }}>
              {itemReqs.length === 0 ? (
                <div className="empty-state">No data available</div>
              ) : (
                <ResponsiveContainer width="100%" height="100%">
                  <BarChart data={itemReqs} margin={{ top: 20, right: 30, left: 20, bottom: 5 }}>
                    <CartesianGrid strokeDasharray="3 3" vertical={false} stroke="#e2e8f0" />
                    <XAxis dataKey="name" tick={{ fontSize: 12 }} axisLine={false} tickLine={false} />
                    <YAxis tick={{ fontSize: 12 }} axisLine={false} tickLine={false} tickFormatter={(val) => `${val}M`} />
                    <RechartsTooltip content={<CustomTooltip />} />
                    <Bar dataKey="meter" name="Cloth (Meters)" fill="#f59e0b" radius={[4, 4, 0, 0]} barSize={40}>
                      {itemReqs.map((entry, index) => (
                        <Cell key={`cell-${index}`} fill={COLORS[index % COLORS.length]} />
                      ))}
                    </Bar>
                  </BarChart>
                </ResponsiveContainer>
              )}
            </div>
          </div>

          {/* 2. Line Chart: Region-wise Cost */}
          <div className="card" style={{ padding: '24px' }}>
            <h2 className="card-title" style={{ marginBottom: '20px' }}><Map size={18} /> Tailoring Cost by Region</h2>
            <div style={{ width: '100%', height: 300 }}>
              {regionData.length === 0 ? (
                <div className="empty-state">No data available</div>
              ) : (
                <ResponsiveContainer width="100%" height="100%">
                  <LineChart data={regionData} margin={{ top: 20, right: 30, left: 20, bottom: 5 }}>
                    <CartesianGrid strokeDasharray="3 3" vertical={false} stroke="#e2e8f0" />
                    <XAxis dataKey="name" tick={{ fontSize: 12 }} axisLine={false} tickLine={false} />
                    <YAxis tick={{ fontSize: 12 }} axisLine={false} tickLine={false} tickFormatter={(val) => `₹${(val/1000).toFixed(0)}k`} />
                    <RechartsTooltip content={<CustomTooltip />} />
                    <Line type="monotone" dataKey="cost" name="Tailoring Cost" stroke="#ec4899" strokeWidth={3} dot={{ r: 6, fill: '#ec4899', strokeWidth: 2, stroke: '#fff' }} activeDot={{ r: 8 }} />
                  </LineChart>
                </ResponsiveContainer>
              )}
            </div>
          </div>

          {/* 3. Pie Chart: Cost Analysis by Item */}
          <div className="card" style={{ padding: '24px' }}>
            <h2 className="card-title" style={{ marginBottom: '20px' }}><Coins size={18} /> Cost Breakdown by Item</h2>
            <div style={{ width: '100%', height: 300 }}>
              {itemCosts.length === 0 ? (
                <div className="empty-state">No data available</div>
              ) : (
                <ResponsiveContainer width="100%" height="100%">
                  <PieChart>
                    <Pie
                      data={itemCosts}
                      cx="50%"
                      cy="50%"
                      innerRadius={60}
                      outerRadius={100}
                      paddingAngle={5}
                      dataKey="cost"
                      nameKey="name"
                      label={({ name, percent }) => `${name} ${(percent * 100).toFixed(0)}%`}
                    >
                      {itemCosts.map((entry, index) => (
                        <Cell key={`cell-${index}`} fill={COLORS[index % COLORS.length]} />
                      ))}
                    </Pie>
                    <RechartsTooltip content={<CustomTooltip />} />
                  </PieChart>
                </ResponsiveContainer>
              )}
            </div>
          </div>

          {/* 4. Scatter Plot: Students vs Tailoring Cost (Region Level) */}
          <div className="card" style={{ padding: '24px' }}>
            <h2 className="card-title" style={{ marginBottom: '20px' }}><TrendingUp size={18} /> Cost vs Student Correlation</h2>
            <div style={{ width: '100%', height: 300 }}>
              {regionData.length === 0 ? (
                <div className="empty-state">No data available</div>
              ) : (
                <ResponsiveContainer width="100%" height="100%">
                  <ScatterChart margin={{ top: 20, right: 30, left: 20, bottom: 20 }}>
                    <CartesianGrid strokeDasharray="3 3" stroke="#e2e8f0" />
                    <XAxis type="number" dataKey="students" name="Students" tick={{ fontSize: 12 }} axisLine={false} tickLine={false} label={{ value: 'Total Students', position: 'insideBottom', offset: -10 }} />
                    <YAxis type="number" dataKey="cost" name="Tailoring Cost" tick={{ fontSize: 12 }} axisLine={false} tickLine={false} tickFormatter={(val) => `₹${(val/1000).toFixed(0)}k`} label={{ value: 'Cost (₹)', angle: -90, position: 'insideLeft', offset: -10 }} />
                    <ZAxis type="category" dataKey="name" name="Region" />
                    <RechartsTooltip cursor={{ strokeDasharray: '3 3' }} content={<CustomTooltip />} />
                    <Scatter name="Regions" data={regionData} fill="#3b82f6">
                      {regionData.map((entry, index) => (
                        <Cell key={`cell-${index}`} fill={COLORS[(index + 3) % COLORS.length]} />
                      ))}
                    </Scatter>
                  </ScatterChart>
                </ResponsiveContainer>
              )}
            </div>
          </div>
        </div>
      </div>
    );
  }

  // 3. Textbook specialized dashboard
  if (dashboardView === 'ncert' || dashboardView === 'samacheer') {
    const syllabusFilter = dashboardView === 'ncert' ? 'NCERT' : 'Samacheer';
    const syllabusBooks = textbooks.filter(tb => tb.syllabus === syllabusFilter);
    const syllabusBookIds = new Set(syllabusBooks.map(b => b.id));
    const syllabusDists = filteredTextbookDistributions.filter(td => syllabusBookIds.has(td.textbookId));

    const syllabusSummary = calculateOverallTextbooks(
      regions, zones, filteredSchools, filteredStudentCounts, syllabusBooks, syllabusDists
    );

    const completionRate = syllabusSummary.totalTarget > 0 
      ? ((syllabusSummary.totalAvailable / syllabusSummary.totalTarget) * 100).toFixed(1)
      : '0.0';

    // Region-wise demand
    const regionDemand = regions.map(reg => {
      const report = calculateRegionTextbooks(reg, zones, filteredSchools, filteredStudentCounts, syllabusBooks, syllabusDists);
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

      const report = calculateOverallTextbooks(regions, zones, filteredSchools, filteredStudentCounts, classBooks, classDists);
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
            {type === 'admin' && (
              <select 
                value={dashboardView} 
                onChange={e => setDashboardView(e.target.value)}
                style={{ padding: '6px 14px', fontSize: '0.8rem', borderRadius: '6px', border: '1px solid var(--border-color)', background: '#fff', color: 'var(--text-main)', fontWeight: '600', cursor: 'pointer', marginRight: '8px' }}
              >
                <option value="admin">System Overview</option>
                <option value="students">Student Statistics</option>
                <option value="uniform">Uniform & Tailoring</option>
                <option value="ncert">NCERT Textbooks</option>
                <option value="samacheer">Samacheer Textbooks</option>
              </select>
            )}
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
                {formatCurrency(dashboardView === 'ncert' ? (allocatedBudgets?.ncertBooks || 0) : (allocatedBudgets?.samacheerBooks || 0))}
              </div>
            </div>
            <div className="kpi-icon-wrapper primary">
              <Database size={24} />
            </div>
          </div>

          <div className="kpi-card" style={{ gridColumn: 'span 2' }}>
            <div>
              <div className="kpi-label">Remaining Balance</div>
              <div className="kpi-val" style={{ color: ((dashboardView === 'ncert' ? (allocatedBudgets?.ncertBooks || 0) : (allocatedBudgets?.samacheerBooks || 0)) - syllabusSummary.totalNetRequirementCost) >= 0 ? '#10b981' : '#e11d48', fontWeight: '800' }}>
                {formatCurrency((dashboardView === 'ncert' ? (allocatedBudgets?.ncertBooks || 0) : (allocatedBudgets?.samacheerBooks || 0)) - syllabusSummary.totalNetRequirementCost)}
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
  }

  if (dashboardView === 'students') {
    const totalStudents = overall.students || 0;
    const boysPct = totalStudents > 0 ? ((overall.boys / totalStudents) * 100).toFixed(1) : '0.0';
    const girlsPct = totalStudents > 0 ? ((overall.girls / totalStudents) * 100).toFixed(1) : '0.0';

    const regionData = regions.map(reg => {
      const summary = calculateRegionSummary(
        reg, zones, filteredSchools, filteredStudentCounts, 
        uniformConfigurations, tailoringCosts, uniformItems
      );
      return {
        id: reg.id,
        name: reg.name,
        students: summary.students
      };
    }).sort((a, b) => b.students - a.students);

    const maxRegionStudents = regionData.length > 0 ? Math.max(...regionData.map(r => r.students), 1) : 1;

    const classData = classLevels.map(cl => {
      const matchingCounts = filteredStudentCounts.filter(sc => sc.classId === cl.name);
      const boys = matchingCounts.reduce((acc, curr) => acc + (curr.boysCount || 0), 0);
      const girls = matchingCounts.reduce((acc, curr) => acc + (curr.girlsCount || 0), 0);
      return {
        name: cl.name,
        boys,
        girls,
        total: boys + girls
      };
    }).filter(c => c.total > 0);

    const maxClassStudents = classData.length > 0 ? Math.max(...classData.map(c => c.total), 1) : 1;

    const casteData = casteCategories.map(caste => {
      let boys = 0;
      let girls = 0;
      filteredStudentCounts.forEach(sc => {
        const casteVal = sc.casteCounts?.[caste.id];
        if (casteVal) {
          boys += casteVal.boysCount || 0;
          girls += casteVal.girlsCount || 0;
        }
      });
      return {
        name: caste.name,
        boys,
        girls,
        total: boys + girls
      };
    });

    const maxCasteStudents = casteData.length > 0 ? Math.max(...casteData.map(c => c.total), 1) : 1;

    return (
      <div className="page-fade-in">
        <div className="page-header" style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', flexWrap: 'wrap', gap: '16px', marginBottom: '24px' }}>
          <div className="page-title-group">
            <h1>Student Enrollment Dashboard</h1>
            <p>Demographic analytics, gender splits, class-wise distribution, and caste aggregates.</p>
          </div>

          <div style={{ display: 'flex', gap: '4px', alignItems: 'center', background: '#f8fafc', padding: '4px', borderRadius: '8px', border: '1px solid var(--border-color)' }}>
            {type === 'admin' && (
              <select 
                value={dashboardView} 
                onChange={e => setDashboardView(e.target.value)}
                style={{ padding: '6px 14px', fontSize: '0.8rem', borderRadius: '6px', border: '1px solid var(--border-color)', background: '#fff', color: 'var(--text-main)', fontWeight: '600', cursor: 'pointer', marginRight: '8px' }}
              >
                <option value="admin">System Overview</option>
                <option value="students">Student Statistics</option>
                <option value="uniform">Uniform & Tailoring</option>
                <option value="ncert">NCERT Textbooks</option>
                <option value="samacheer">Samacheer Textbooks</option>
              </select>
            )}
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

        <div className="kpi-grid">
          <div className="kpi-card">
            <div>
              <div className="kpi-label">Total Student Records</div>
              <div className="kpi-val">{studentCounts.length.toLocaleString()}</div>
              <div style={{ fontSize: '0.75rem', color: 'var(--text-muted)', marginTop: '4px' }}>
                Class-wise entries across schools
              </div>
            </div>
            <div className="kpi-icon-wrapper primary" style={{ color: 'var(--accent-teal)', background: 'var(--accent-teal-glow)' }}>
              <Layers size={24} />
            </div>
          </div>

          <div className="kpi-card">
            <div>
              <div className="kpi-label">Total Students Enrolled</div>
              <div className="kpi-val">{totalStudents.toLocaleString()}</div>
              <div style={{ fontSize: '0.75rem', color: 'var(--text-muted)', marginTop: '4px' }}>
                Boys & Girls enrollment sum
              </div>
            </div>
            <div className="kpi-icon-wrapper primary" style={{ color: 'var(--primary)', background: 'var(--primary-glow)' }}>
              <Users size={24} />
            </div>
          </div>

          <div className="kpi-card">
            <div>
              <div className="kpi-label">Boys Enrolled</div>
              <div className="kpi-val" style={{ color: '#2563eb' }}>{overall.boys.toLocaleString()}</div>
              <div style={{ fontSize: '0.75rem', color: 'var(--text-muted)', marginTop: '4px' }}>
                {boysPct}% of total enrollment
              </div>
            </div>
            <div className="kpi-icon-wrapper primary" style={{ color: '#2563eb', background: 'rgba(37, 99, 235, 0.08)' }}>
              <Users size={24} />
            </div>
          </div>

          <div className="kpi-card">
            <div>
              <div className="kpi-label">Girls Enrolled</div>
              <div className="kpi-val" style={{ color: '#db2777' }}>{overall.girls.toLocaleString()}</div>
              <div style={{ fontSize: '0.75rem', color: 'var(--text-muted)', marginTop: '4px' }}>
                {girlsPct}% of total enrollment
              </div>
            </div>
            <div className="kpi-icon-wrapper primary" style={{ color: '#db2777', background: 'rgba(219, 39, 119, 0.08)' }}>
              <Users size={24} />
            </div>
          </div>
        </div>

        <div className="chart-container-flex">
          <div className="card">
            <h2 className="card-title"><Layers size={18} /> Students by Class Level</h2>
            <div className="bar-chart-custom">
              {classData.length === 0 ? (
                <div className="empty-state">No student counts recorded yet</div>
              ) : (
                classData.map(c => {
                  const widthPct = Math.min((c.total / maxClassStudents) * 100, 100);
                  return (
                    <div key={c.name} className="bar-chart-row">
                      <div className="bar-chart-label">{c.name}</div>
                      <div className="bar-chart-track">
                        <div className="bar-chart-fill" style={{ width: `${widthPct}%`, background: 'linear-gradient(to right, var(--primary), #818cf8)' }}></div>
                      </div>
                      <div className="bar-chart-val">{c.total.toLocaleString()} ({c.boys.toLocaleString()}B / {c.girls.toLocaleString()}G)</div>
                    </div>
                  );
                })
              )}
            </div>
          </div>

          <div style={{ display: 'flex', flexDirection: 'column', gap: '28px', flex: 1 }}>
            <div className="card" style={{ marginBottom: 0 }}>
              <h2 className="card-title"><Users size={18} /> Boys vs Girls Split</h2>
              {totalStudents === 0 ? (
                <div className="empty-state">No student data recorded yet</div>
              ) : (
                <div>
                  <div className="gender-ring-wrapper" style={{ display: 'flex', justifyContent: 'space-around', alignItems: 'center', padding: '10px 0' }}>
                    <div className="gender-box" style={{ display: 'flex', flexDirection: 'column', alignItems: 'center' }}>
                      <span style={{ fontSize: '2rem', fontWeight: '800', color: '#2563eb' }}>{boysPct}%</span>
                      <span style={{ color: 'var(--text-muted)', fontSize: '0.85rem' }}>Boys ({overall.boys.toLocaleString()})</span>
                    </div>
                    <div style={{ height: '60px', width: '1px', backgroundColor: 'var(--border-color)' }}></div>
                    <div className="gender-box" style={{ display: 'flex', flexDirection: 'column', alignItems: 'center' }}>
                      <span style={{ fontSize: '2rem', fontWeight: '800', color: '#db2777' }}>{girlsPct}%</span>
                      <span style={{ color: 'var(--text-muted)', fontSize: '0.85rem' }}>Girls ({overall.girls.toLocaleString()})</span>
                    </div>
                  </div>
                  <div style={{ height: '12px', width: '100%', backgroundColor: 'rgba(0,0,0,0.05)', borderRadius: '6px', display: 'flex', overflow: 'hidden', marginTop: '16px' }}>
                    <div style={{ width: `${boysPct}%`, backgroundColor: '#2563eb' }}></div>
                    <div style={{ width: `${girlsPct}%`, backgroundColor: '#db2777' }}></div>
                  </div>
                </div>
              )}
            </div>

            <div className="card" style={{ marginBottom: 0 }}>
              <h2 className="card-title"><Map size={18} /> Students by Region</h2>
              <div className="bar-chart-custom">
                {regionData.length === 0 ? (
                  <div className="empty-state">No student data recorded yet</div>
                ) : (
                  regionData.map(reg => {
                    const widthPct = Math.min((reg.students / maxRegionStudents) * 100, 100);
                    return (
                      <div key={reg.id || reg.name} className="bar-chart-row">
                        <div className="bar-chart-label" title={reg.name}>{reg.name}</div>
                        <div className="bar-chart-track">
                          <div className="bar-chart-fill" style={{ width: `${widthPct}%`, background: 'linear-gradient(to right, var(--accent-teal), #0f766e)' }}></div>
                        </div>
                        <div className="bar-chart-val">{reg.students.toLocaleString()}</div>
                      </div>
                    );
                  })
                )}
              </div>
            </div>
          </div>
        </div>

        <div className="card" style={{ marginTop: '24px' }}>
          <h2 className="card-title"><Users size={18} /> Caste Category Distribution</h2>
          <div className="bar-chart-custom" style={{ marginTop: '16px' }}>
            {casteData.length === 0 ? (
              <div className="empty-state">No caste data available</div>
            ) : (
              casteData.map(c => {
                const widthPct = Math.min((c.total / maxCasteStudents) * 100, 100);
                return (
                  <div key={c.name} className="bar-chart-row">
                    <div className="bar-chart-label" style={{ fontWeight: '600' }}>{c.name} Category</div>
                    <div className="bar-chart-track">
                      <div className="bar-chart-fill" style={{ width: `${widthPct}%`, background: 'linear-gradient(to right, var(--accent-amber), #d97706)' }}></div>
                    </div>
                    <div className="bar-chart-val">{c.total.toLocaleString()} ({c.boys.toLocaleString()} Boys / {c.girls.toLocaleString()} Girls)</div>
                  </div>
                );
              })
            )}
          </div>
        </div>
      </div>
    );
  }

  return null;
};

export default Dashboard;
