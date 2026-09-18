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


const AdminDashboard = () => {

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
            
              <select 
                value="admin"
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

          <Link to="/notebooks/ncert/dashboard" className="portal-card light-theme" style={{ display: 'flex', gap: '16px', textDecoration: 'none', border: '1px solid var(--border-color)', transition: 'all 0.2s' }}>
            <div className="portal-card-icon notebooks-theme" style={{ display: 'flex', alignItems: 'center', justifyContent: 'center', width: '48px', height: '48px', borderRadius: '12px', background: 'rgba(79, 70, 229, 0.1)', color: '#4f46e5' }}>
              <BookMarked size={26} />
            </div>
            <div style={{ flex: 1 }}>
              <h3 style={{ fontSize: '1.1rem', fontWeight: '700', color: 'var(--text-main)', marginBottom: '4px' }}>Cursive Notebooks Dashboard</h3>
              <p style={{ fontSize: '0.825rem', color: 'var(--text-muted)', lineHeight: '1.4', marginBottom: '0' }}>Manage cursive notebook catalog, class-wise configurations, and distribution tracking.</p>
            </div>
          </Link>

          <Link to="/notebooks/samacheer/dashboard" className="portal-card light-theme" style={{ display: 'flex', gap: '16px', textDecoration: 'none', border: '1px solid var(--border-color)', transition: 'all 0.2s' }}>
            <div className="portal-card-icon notebooks-theme" style={{ display: 'flex', alignItems: 'center', justifyContent: 'center', width: '48px', height: '48px', borderRadius: '12px', background: 'rgba(13, 148, 136, 0.1)', color: '#0d9488' }}>
              <BookMarked size={26} />
            </div>
            <div style={{ flex: 1 }}>
              <h3 style={{ fontSize: '1.1rem', fontWeight: '700', color: 'var(--text-main)', marginBottom: '4px' }}>Exercise Notebooks Dashboard</h3>
              <p style={{ fontSize: '0.825rem', color: 'var(--text-muted)', lineHeight: '1.4', marginBottom: '0' }}>Manage exercise notebook catalog, class-wise configurations, and distribution tracking.</p>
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
};

export default AdminDashboard;
