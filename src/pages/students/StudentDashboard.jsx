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


const StudentDashboard = () => {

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
            
              <select 
                value="students"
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
};

export default StudentDashboard;
