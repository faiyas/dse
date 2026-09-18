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


const UniformDashboard = () => {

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
            
              <select 
                value="uniform"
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
              <div className="kpi-label">Cloth Budget</div>
              <div className="kpi-val" style={{ color: 'var(--primary)', fontWeight: '800' }}>{formatCurrency(allocatedBudgets?.clothBudget || 0)}</div>
            </div>
            <div className="kpi-icon-wrapper primary">
              <Database size={24} />
            </div>
          </div>

          <div className="kpi-card" style={{ gridColumn: 'span 2' }}>
            <div>
              <div className="kpi-label">Stitching Budget</div>
              <div className="kpi-val" style={{ color: 'var(--primary)', fontWeight: '800' }}>{formatCurrency(allocatedBudgets?.stitchingBudget || 0)}</div>
            </div>
            <div className="kpi-icon-wrapper primary">
              <Database size={24} />
            </div>
          </div>

          <div className="kpi-card" style={{ gridColumn: 'span 2' }}>
            <div>
              <div className="kpi-label">Stitching Cost Incurred</div>
              <div className="kpi-val" style={{ color: 'var(--accent-rose)', fontWeight: '800' }}>{formatCurrency(overall.totalTailoringCost)}</div>
            </div>
            <div className="kpi-icon-wrapper rose">
              <Coins size={24} />
            </div>
          </div>

          <div className="kpi-card" style={{ gridColumn: 'span 2' }}>
            <div>
              <div className="kpi-label">Stitching Balance</div>
              <div className="kpi-val" style={{ color: ((allocatedBudgets?.stitchingBudget || 0) - overall.totalTailoringCost) >= 0 ? '#10b981' : '#e11d48', fontWeight: '800' }}>
                {formatCurrency((allocatedBudgets?.stitchingBudget || 0) - overall.totalTailoringCost)}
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
};

export default UniformDashboard;
