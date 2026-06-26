import React, { useContext } from 'react';
import { Link } from 'react-router-dom';
import { AppContext } from '../context/AppContext';
import { BookOpen, Building2, Shirt, ArrowRight, ShieldCheck, Database, Users } from 'lucide-react';

const PortalHome = () => {
  const { regions, schools, studentCounts } = useContext(AppContext);

  // Quick stats calculation - ensure studentCounts is an array
  const totalRegions = regions?.length || 0;
  const totalSchools = schools?.length || 0;
  const totalStudents = Array.isArray(studentCounts) 
    ? studentCounts.reduce((acc, curr) => acc + (curr.boysCount || 0) + (curr.girlsCount || 0), 0) 
    : 0;

  const modules = [
    {
      title: 'Admin Control',
      description: 'Manage regions, zones, and schools. Establish the core organizational structure.',
      path: '/admin/dashboard',
      icon: Building2,
      themeClass: 'admin-theme'
    },
    {
      title: 'Student Enrollment',
      description: 'Collect class-wise student enrollment metrics, caste breakdowns, and genders per school.',
      path: '/students/dashboard',
      icon: Users,
      themeClass: 'students-theme'
    },
    {
      title: 'Uniform Management',
      description: 'Configure uniform items, tailoring cost templates, and generate student allocation reports.',
      path: '/uniform/dashboard',
      icon: Shirt,
      themeClass: 'uniform-theme'
    },
    {
      title: 'Textbook Ledger',
      description: 'Open NCERT and Samacheer textbooks inventories, track distribution ledgers, and view reports.',
      path: '/textbooks',
      icon: BookOpen,
      themeClass: 'textbooks-theme'
    }
  ];

  return (
    <div className="portal-page animate-fade-in">
      <div className="portal-shell">
        <div className="portal-header">
          <div className="logo-icon">
            <ShieldCheck size={28} strokeWidth={2.5} />
          </div>
          <div>
            <h1>DSE Distribution Portal</h1>
            <p>Uniform & Textbook Allocation and Logistics Management System</p>
          </div>
        </div>

        {/* Live Stats Bar */}
        <div className="portal-stats-bar">
          <div className="portal-stat-item">
            <span className="portal-stat-val">{totalRegions}</span>
            <span className="portal-stat-lbl">Regions</span>
          </div>
          <div className="portal-stat-divider"></div>
          <div className="portal-stat-item">
            <span className="portal-stat-val">{totalSchools}</span>
            <span className="portal-stat-lbl">Schools</span>
          </div>
          <div className="portal-stat-divider"></div>
          <div className="portal-stat-item">
            <span className="portal-stat-val">{totalStudents.toLocaleString()}</span>
            <span className="portal-stat-lbl">Students</span>
          </div>
        </div>

        {/* Modules Grid */}
        <div className="portal-grid">
          {modules.map((module) => {
            const Icon = module.icon;
            return (
              <Link key={module.title} to={module.path} className="portal-card">
                <div className={`portal-card-icon ${module.themeClass}`}>
                  <Icon size={28} />
                </div>
                <div>
                  <h2>{module.title}</h2>
                  <p>{module.description}</p>
                </div>
                <div className="portal-card-arrow">
                  <span>Enter Workspace</span>
                  <ArrowRight size={16} />
                </div>
              </Link>
            );
          })}
        </div>

        <div className="portal-footer">
          <div style={{ display: 'flex', flexWrap: 'wrap', alignItems: 'center', justifyContent: 'center', gap: '8px', marginBottom: '8px', textAlign: 'center' }}>
            <Database size={14} />
            <span>SQLite REST Sync • Connected to Backend API</span>
          </div>
          <div style={{ display: 'flex', flexWrap: 'wrap', alignItems: 'center', justifyContent: 'center', gap: '8px 16px', marginBottom: '12px', fontSize: '0.8rem', fontWeight: '500', textAlign: 'center' }}>
            <a href="http://127.0.0.1:8000/admin/" target="_blank" rel="noopener noreferrer" style={{ textDecoration: 'underline', color: 'var(--primary)' }}>System Admin</a>
            <span className="footer-bullet">•</span>
            <a href="http://127.0.0.1:8000/uniform-admin/" target="_blank" rel="noopener noreferrer" style={{ textDecoration: 'underline', color: 'var(--accent-rose)' }}>Uniform Admin</a>
            <span className="footer-bullet">•</span>
            <a href="http://127.0.0.1:8000/textbook-admin/" target="_blank" rel="noopener noreferrer" style={{ textDecoration: 'underline', color: 'var(--accent-teal)' }}>Textbook Admin</a>
          </div>
          <div>Department of School Education • Administration Panel v1.0.0</div>
        </div>
      </div>
    </div>
  );
};

export default PortalHome;
