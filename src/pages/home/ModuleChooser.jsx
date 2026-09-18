import React, { useContext } from 'react';
import { useNavigate } from 'react-router-dom';
import { BookOpen, ChevronRight, LayoutDashboard, LogOut, ShieldCheck, Shirt } from 'lucide-react';
import { AuthContext } from '../../context/AuthContext';
import { AppContext } from '../../context/AppContext';

const ModuleChooser = () => {
  const navigate = useNavigate();
  const { logout } = useContext(AuthContext);
  const { schools, studentCounts, uniformItems, textbooks } = useContext(AppContext);

  const totalStudents = (studentCounts || []).reduce((sum, count) => (
    sum + (count.boysCount || 0) + (count.girlsCount || 0)
  ), 0);

  const modules = [
    {
      title: 'Admin',
      subtitle: 'Schools, users, regions, zones, years and budgets',
      icon: ShieldCheck,
      stat: `${(schools || []).length} schools`,
      color: '#4f46e5',
      path: '/admin/dashboard'
    },
    {
      title: 'Uniform',
      subtitle: 'Uniform master, configuration, stitching costs, distribution and reports',
      icon: Shirt,
      stat: `${(uniformItems || []).length} items`,
      color: '#0d9488',
      path: '/uniform/dashboard'
    },
    {
      title: 'Textbook',
      subtitle: 'Separated NCERT and Samacheer master data, distribution and reports',
      icon: BookOpen,
      stat: `${(textbooks || []).length} books`,
      color: '#d97706',
      path: '/textbooks'
    }
  ];

  return (
    <div style={{ minHeight: '100vh', background: '#f8fafc', color: '#0f172a', fontFamily: '"Inter", "Roboto", sans-serif' }}>
      <header style={{ height: '76px', borderBottom: '1px solid #e2e8f0', background: '#fff', display: 'flex', alignItems: 'center', justifyContent: 'space-between', padding: '0 32px' }}>
        <div style={{ display: 'flex', alignItems: 'center', gap: '12px' }}>
          <div style={{ width: '44px', height: '44px', borderRadius: '12px', background: '#4f46e5', color: '#fff', display: 'flex', alignItems: 'center', justifyContent: 'center', boxShadow: '0 10px 18px rgba(79,70,229,0.22)' }}>
            <LayoutDashboard size={24} />
          </div>
          <div>
            <div style={{ fontSize: '1.2rem', fontWeight: 800 }}>DSE Portal</div>
            <div style={{ fontSize: '0.82rem', color: '#64748b' }}>{totalStudents.toLocaleString()} students in current year</div>
          </div>
        </div>

        <button
          type="button"
          onClick={() => {
            logout();
            navigate('/');
          }}
          className="btn btn-secondary"
          style={{ display: 'inline-flex', alignItems: 'center', gap: '8px' }}
        >
          <LogOut size={16} /> Logout
        </button>
      </header>

      <main style={{ maxWidth: '1120px', margin: '0 auto', padding: '48px 24px' }}>
        <div style={{ marginBottom: '28px' }}>
          <h1 style={{ fontSize: '2rem', lineHeight: 1.2, margin: 0, fontWeight: 800 }}>Choose Workspace</h1>
          <p style={{ margin: '8px 0 0', color: '#64748b', fontSize: '1rem' }}>Open the section you want to manage.</p>
        </div>

        <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(260px, 1fr))', gap: '18px' }}>
          {modules.map(module => {
            const Icon = module.icon;
            return (
              <button
                key={module.title}
                type="button"
                onClick={() => navigate(module.path)}
                style={{
                  textAlign: 'left',
                  border: '1px solid #dbe3ef',
                  background: '#fff',
                  borderRadius: '8px',
                  padding: '22px',
                  minHeight: '190px',
                  cursor: 'pointer',
                  boxShadow: '0 8px 18px rgba(15,23,42,0.05)',
                  display: 'flex',
                  flexDirection: 'column',
                  justifyContent: 'space-between'
                }}
              >
                <div>
                  <div style={{ width: '48px', height: '48px', borderRadius: '8px', background: `${module.color}14`, color: module.color, display: 'flex', alignItems: 'center', justifyContent: 'center', marginBottom: '18px' }}>
                    <Icon size={24} />
                  </div>
                  <h2 style={{ fontSize: '1.25rem', margin: 0, fontWeight: 800 }}>{module.title}</h2>
                  <p style={{ fontSize: '0.92rem', color: '#64748b', lineHeight: 1.5, margin: '8px 0 0' }}>{module.subtitle}</p>
                </div>

                <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', marginTop: '18px', color: module.color, fontWeight: 700 }}>
                  <span>{module.stat}</span>
                  <ChevronRight size={18} />
                </div>
              </button>
            );
          })}
        </div>

        <div style={{ marginTop: '22px', display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(220px, 1fr))', gap: '12px' }}>
          <button type="button" className="btn btn-secondary" onClick={() => navigate('/students/dashboard')}>Student Dashboard</button>
          <button type="button" className="btn btn-secondary" onClick={() => navigate('/textbooks/ncert/dashboard')}>NCERT Textbooks</button>
          <button type="button" className="btn btn-secondary" onClick={() => navigate('/textbooks/samacheer/dashboard')}>Samacheer Textbooks</button>
        </div>
      </main>
    </div>
  );
};

export default ModuleChooser;
