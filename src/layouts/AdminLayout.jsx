import React, { useContext, useState, useEffect } from 'react';
import { NavLink, Link, useLocation, useNavigate } from 'react-router-dom';
import { AppContext } from '../context/AppContext';
import {
  LayoutDashboard, Map, MapPin, School, Users,
  Shirt, Settings, Coins, FileText, BookOpen, Layers,
  ChevronLeft, ChevronRight, Menu, X, Table, CheckSquare, BookMarked, ShieldCheck, LogOut, Calendar
} from 'lucide-react';
import { AuthContext } from '../context/AuthContext';

const AdminLayout = ({ children, title, section = 'admin' }) => {
  const { regions, zones, schools, studentCounts, loading, academicYears, selectedYearId, changeAcademicYear } = useContext(AppContext);
  const { logout } = useContext(AuthContext);
  const location = useLocation();
  const navigate = useNavigate();

  // Sidebar collapse states
  const [isCollapsed, setIsCollapsed] = useState(() => {
    return localStorage.getItem('sidebar-collapsed') === 'true';
  });
  const [isMobileOpen, setIsMobileOpen] = useState(false);

  // Close mobile drawer on route change
  useEffect(() => {
    setIsMobileOpen(false);
  }, [location.pathname]);

  const toggleSidebar = () => {
    setIsCollapsed(prev => {
      const nextVal = !prev;
      localStorage.setItem('sidebar-collapsed', String(nextVal));
      return nextVal;
    });
  };

  // Safe total students
  const totalStudents = Array.isArray(studentCounts)
    ? studentCounts.reduce((acc, c) => acc + (c.boysCount || 0) + (c.girlsCount || 0), 0)
    : 0;

  // Detect which textbook sub-section we're in
  const inNcert     = location.pathname.startsWith('/textbooks/ncert');
  const inSamacheer = location.pathname.startsWith('/textbooks/samacheer');

  // Detect which notebook sub-section we're in
  const inNotebookNcert     = location.pathname.startsWith('/notebooks/ncert');
  const inNotebookSamacheer = location.pathname.startsWith('/notebooks/samacheer');

  const menuGroups = {
    admin: {
      label: 'Admin Control',
      backLink: null,
      items: [
        { name: 'Dashboard',          path: '/admin/dashboard', icon: LayoutDashboard },
        { name: 'Academic Years',     path: '/admin/academic-years', icon: Calendar },
        { name: 'User Management',    path: '/admin/users',     icon: ShieldCheck },
        { name: 'Region Management',  path: '/admin/regions',   icon: Map },
        { name: 'Zone Management',    path: '/admin/zones',     icon: MapPin },
        { name: 'School Management',  path: '/admin/schools',   icon: School },
        { name: 'Budget Allocation',  path: '/admin/budget',    icon: Coins },
        { name: 'Govt Annexures',     path: '/admin/annexures', icon: Table },
      ],
    },
    students: {
      label: 'Student Enrollment',
      backLink: null,
      items: [
        { name: 'Student Dashboard',  path: '/students/dashboard',  icon: LayoutDashboard },
        { name: 'Counts Collection',  path: '/students/collection', icon: Users },
      ],
    },
    uniform: {
      label: 'Uniform Management',
      backLink: null,
      items: [
        { name: 'Uniform Dashboard',  path: '/uniform/dashboard', icon: LayoutDashboard },
        { name: 'Item Master',        path: '/uniform/items',     icon: Shirt },
        { name: 'Configuration',      path: '/uniform/configs',   icon: Settings },
        { name: 'Tailoring Costs',    path: '/uniform/costs',     icon: Coins },
        { name: 'Distribution',       path: '/uniform/distribution', icon: CheckSquare },
        { name: 'Reports',            path: '/uniform/reports',   icon: FileText },
      ],
    },
    // Textbook home — shown when on /textbooks exactly
    textbooks: {
      label: 'Textbook Ledger',
      backLink: null,
      items: [],
    },
    // Notebook section
    notebooks: {
      label: 'Notebook Management',
      backLink: null,
      items: [],
    },
  };

  const activeMenu = menuGroups[section] || menuGroups.admin;

  // Label shown above the nav for textbooks depends on sub-section
  const sectionLabel = section === 'textbooks'
    ? inNcert ? 'NCERT Syllabus' : inSamacheer ? 'Samacheer Kalvi' : 'Textbook Ledger'
    : section === 'notebooks'
    ? inNotebookNcert ? 'NCERT Notebooks' : inNotebookSamacheer ? 'Samacheer Notebooks' : 'Notebook Management'
    : activeMenu.label;

  return (
    <div className={`layout-container ${isCollapsed ? 'sidebar-collapsed' : ''}`}>
      {/* Mobile Drawer Overlay */}
      {isMobileOpen && (
        <div className="sidebar-overlay" onClick={() => setIsMobileOpen(false)} />
      )}

      {/* ── Sidebar ───────────────────────────────────────── */}
      <aside className={`sidebar ${isMobileOpen ? 'mobile-open' : ''}`}>
        {/* Floating toggle button for desktop collapse/expand */}
        <button 
          onClick={toggleSidebar} 
          className="sidebar-toggle-btn"
          title={isCollapsed ? "Expand Sidebar" : "Collapse Sidebar"}
        >
          {isCollapsed ? <ChevronRight size={14} /> : <ChevronLeft size={14} />}
        </button>

        <div className="sidebar-logo">
          <Link to="/" className="sidebar-logo-link" style={{ display: 'flex', alignItems: 'center', gap: '12px', width: '100%' }}>
            <div className="logo-icon" style={{ flexShrink: 0 }}>
              <Shirt size={22} strokeWidth={2.5} />
            </div>
            <span className="logo-text">DSE Portal</span>
          </Link>
          <button 
            onClick={() => setIsMobileOpen(false)} 
            className="mobile-close-btn"
            title="Close Drawer"
          >
            <X size={20} />
          </button>
        </div>

        {/* Workspace switcher select */}
        {!isCollapsed ? (
          <div className="workspace-switcher" style={{ padding: '16px', borderBottom: '1px solid var(--border-color)', background: '#f8fafc' }}>
            <div className="workspace-switcher-title" style={{ fontSize: '0.75rem', textTransform: 'uppercase', color: 'var(--text-muted)', fontWeight: '700', marginBottom: '8px', letterSpacing: '0.5px' }}>
              Workspace
            </div>
            <select 
              className="form-control"
              value={section}
              onChange={(e) => {
                const val = e.target.value;
                if (val === 'admin') navigate('/admin/dashboard');
                else if (val === 'students') navigate('/students/dashboard');
                else if (val === 'uniform') navigate('/uniform/dashboard');
                else if (val === 'textbooks') navigate('/textbooks');
                else if (val === 'notebooks') navigate('/notebooks');
              }}
              style={{ fontWeight: '600', color: 'var(--text-main)', border: '1px solid var(--border-color)', cursor: 'pointer', padding: '8px 12px' }}
            >
              <option value="admin">⚙️ Admin</option>
              <option value="students">👥 Students</option>
              <option value="uniform">👕 Uniform</option>
              <option value="textbooks">📚 Books</option>
              <option value="notebooks">📓 Notebooks</option>
            </select>
          </div>
        ) : (
          <div className="workspace-switcher" style={{ padding: '20px 0', borderBottom: '1px solid var(--border-color)', display: 'flex', justifyContent: 'center', cursor: 'pointer' }} onClick={() => setIsCollapsed(false)} title="Change Workspace">
             {section === 'admin' && <Settings size={20} color="var(--accent-teal)" />}
             {section === 'students' && <Users size={20} color="#3b82f6" />}
             {section === 'uniform' && <Shirt size={20} color="#8b5cf6" />}
             {section === 'textbooks' && <BookOpen size={20} color="#f59e0b" />}
             {section === 'notebooks' && <BookMarked size={20} color="#ec4899" />}
          </div>
        )}

        {/* Section label */}
        <div className="sidebar-section-title">{sectionLabel}</div>

        {/* Textbook sub-section divider labels */}
        {section === 'textbooks' && !inNcert && !inSamacheer && (
          <nav className="sidebar-menu">
            {/* Home link */}
            <NavLink
              to="/textbooks"
              end
              className={({ isActive }) => `menu-item ${isActive ? 'active' : ''}`}
            >
              <BookOpen size={20} />
              <span>Textbook Home</span>
            </NavLink>
          </nav>
        )}

        {/* NCERT sub-navigation */}
        {section === 'textbooks' && inNcert && (
          <nav className="sidebar-menu">
            <Link to="/textbooks" className="menu-item" style={{ color: 'var(--text-muted)', fontStyle: 'italic' }}>
              <ChevronLeft size={18} />
              <span>All Textbooks</span>
            </Link>
            <div style={{ height: 1, background: 'var(--border-color)', margin: '4px 0 8px' }} />
            {[
              { name: 'Dashboard',          path: '/textbooks/ncert/dashboard',    icon: LayoutDashboard },
              { name: 'Master Catalog',     path: '/textbooks/ncert/master',       icon: Table },
              { name: 'Distribution',       path: '/textbooks/ncert/distribution', icon: CheckSquare },
              { name: 'Reports',            path: '/textbooks/ncert/reports',      icon: FileText },
            ].map(item => {
              const Icon = item.icon;
              return (
                <NavLink key={item.path} to={item.path} className={({ isActive }) => `menu-item ${isActive ? 'active' : ''}`}>
                  <Icon size={20} />
                  <span>{item.name}</span>
                </NavLink>
              );
            })}
          </nav>
        )}

        {/* Samacheer sub-navigation */}
        {section === 'textbooks' && inSamacheer && (
          <nav className="sidebar-menu">
            <Link to="/textbooks" className="menu-item" style={{ color: 'var(--text-muted)', fontStyle: 'italic' }}>
              <ChevronLeft size={18} />
              <span>All Textbooks</span>
            </Link>
            <div style={{ height: 1, background: 'var(--border-color)', margin: '4px 0 8px' }} />
            {[
              { name: 'Dashboard',            path: '/textbooks/samacheer/dashboard',    icon: LayoutDashboard },
              { name: 'Master Catalog',       path: '/textbooks/samacheer/master',       icon: Table },
              { name: 'Distribution',         path: '/textbooks/samacheer/distribution', icon: CheckSquare },
              { name: 'Reports',              path: '/textbooks/samacheer/reports',      icon: FileText },
            ].map(item => {
              const Icon = item.icon;
              return (
                <NavLink key={item.path} to={item.path} className={({ isActive }) => `menu-item ${isActive ? 'active' : ''}`}>
                  <Icon size={20} />
                  <span>{item.name}</span>
                </NavLink>
              );
            })}
          </nav>
        )}

        {/* Notebook Home (when no sub-section selected) */}
        {section === 'notebooks' && !inNotebookNcert && !inNotebookSamacheer && (
          <nav className="sidebar-menu">
            <NavLink to="/notebooks" end className={({ isActive }) => `menu-item ${isActive ? 'active' : ''}`}>
              <BookMarked size={20} />
              <span>Notebook Home</span>
            </NavLink>
          </nav>
        )}

        {/* Notebook NCERT sub-navigation */}
        {section === 'notebooks' && inNotebookNcert && (
          <nav className="sidebar-menu">
            <Link to="/notebooks" className="menu-item" style={{ color: 'var(--text-muted)', fontStyle: 'italic' }}>
              <ChevronLeft size={18} />
              <span>All Notebooks</span>
            </Link>
            <div style={{ height: 1, background: 'var(--border-color)', margin: '4px 0 8px' }} />
            {[
              { name: 'Dashboard',          path: '/notebooks/ncert/dashboard',    icon: LayoutDashboard },
              { name: 'Item Master',        path: '/notebooks/ncert/items',        icon: BookMarked },
              { name: 'Configuration',      path: '/notebooks/ncert/configs',      icon: Settings },
              { name: 'Distribution',       path: '/notebooks/ncert/distribution', icon: CheckSquare },
              { name: 'Reports',            path: '/notebooks/ncert/reports',      icon: FileText },
            ].map(item => {
              const Icon = item.icon;
              return (
                <NavLink key={item.path} to={item.path} className={({ isActive }) => `menu-item ${isActive ? 'active' : ''}`}>
                  <Icon size={20} />
                  <span>{item.name}</span>
                </NavLink>
              );
            })}
          </nav>
        )}

        {/* Notebook Samacheer sub-navigation */}
        {section === 'notebooks' && inNotebookSamacheer && (
          <nav className="sidebar-menu">
            <Link to="/notebooks" className="menu-item" style={{ color: 'var(--text-muted)', fontStyle: 'italic' }}>
              <ChevronLeft size={18} />
              <span>All Notebooks</span>
            </Link>
            <div style={{ height: 1, background: 'var(--border-color)', margin: '4px 0 8px' }} />
            {[
              { name: 'Dashboard',            path: '/notebooks/samacheer/dashboard',  icon: LayoutDashboard },
              { name: 'Item Master',          path: '/notebooks/samacheer/items',      icon: BookMarked },
              { name: 'Configuration',        path: '/notebooks/samacheer/configs',    icon: Settings },
              { name: 'Distribution',         path: '/notebooks/samacheer/distribution', icon: CheckSquare },
              { name: 'Reports',              path: '/notebooks/samacheer/reports',    icon: FileText },
            ].map(item => {
              const Icon = item.icon;
              return (
                <NavLink key={item.path} to={item.path} className={({ isActive }) => `menu-item ${isActive ? 'active' : ''}`}>
                  <Icon size={20} />
                  <span>{item.name}</span>
                </NavLink>
              );
            })}
          </nav>
        )}

        {/* Admin, Students, and Uniform sections use the simple item list */}
        {section !== 'textbooks' && section !== 'notebooks' && (
          <nav className="sidebar-menu">
            {activeMenu.items.map((item) => {
              const Icon = item.icon;
              return (
                <NavLink
                  key={item.path}
                  to={item.path}
                  end={item.exact}
                  className={({ isActive }) => `menu-item ${isActive ? 'active' : ''}`}
                >
                  <Icon size={20} />
                  <span>{item.name}</span>
                </NavLink>
              );
            })}
          </nav>
        )}


        <div className="sidebar-footer" style={{ marginTop: 'auto', display: 'flex', flexDirection: 'column', gap: '16px' }}>
          <button onClick={logout} style={{ width: '100%', background: 'rgba(239, 68, 68, 0.1)', border: '1px solid rgba(239, 68, 68, 0.2)', color: '#ef4444', display: 'flex', alignItems: 'center', justifyContent: 'center', gap: '8px', cursor: 'pointer', padding: '12px', fontSize: '13px', fontWeight: '600', borderRadius: '10px', transition: 'all 0.2s ease' }} onMouseOver={(e) => { e.currentTarget.style.background = 'rgba(239, 68, 68, 0.15)' }} onMouseOut={(e) => { e.currentTarget.style.background = 'rgba(239, 68, 68, 0.1)' }}>
            <LogOut size={16} /> Logout Securely
          </button>
          
          <div style={{ display: 'flex', flexDirection: 'column', gap: '6px', borderTop: '1px solid rgba(0,0,0,0.06)', paddingTop: '16px' }}>
            <a href="http://127.0.0.1:8000/admin/" target="_blank" rel="noopener noreferrer" style={{ textDecoration: 'none', fontSize: '11px', color: '#64748b', fontWeight: '500' }}>→ Django System Admin</a>
            <a href="http://127.0.0.1:8000/uniform-admin/" target="_blank" rel="noopener noreferrer" style={{ textDecoration: 'none', fontSize: '11px', color: '#db2777', fontWeight: '500' }}>→ Uniform Backend</a>
            <a href="http://127.0.0.1:8000/textbook-admin/" target="_blank" rel="noopener noreferrer" style={{ textDecoration: 'none', fontSize: '11px', color: '#0d9488', fontWeight: '500' }}>→ Textbook Backend</a>
          </div>
          
          <div style={{ fontSize: '10px', color: '#94a3b8', textAlign: 'center', marginTop: '4px' }}>
            v1.0.0 • SQLite REST Sync
          </div>
        </div>
      </aside>

      {/* ── Main Content ─────────────────────────────────── */}
      <div className="main-wrapper">
        <header className="header">
          <div style={{ display: 'flex', alignItems: 'center', gap: '12px' }}>
            <button 
              onClick={() => setIsMobileOpen(true)} 
              className="mobile-menu-btn"
              title="Open Navigation"
            >
              <Menu size={20} />
            </button>
            <div className="header-title">{title || 'Management System'}</div>
          </div>
          <div className="header-meta" style={{ display: 'flex', alignItems: 'center', gap: '16px', flexWrap: 'wrap' }}>
            {academicYears && academicYears.length > 0 && (
              <div style={{ display: 'flex', alignItems: 'center', gap: '8px', marginRight: '8px' }}>
                <span style={{ fontSize: '12px', color: 'var(--text-muted)', fontWeight: '500' }}>Year:</span>
                <select
                  value={selectedYearId}
                  onChange={(e) => changeAcademicYear(e.target.value)}
                  style={{
                    padding: '4px 10px',
                    borderRadius: '6px',
                    border: '1px solid var(--border-color)',
                    background: 'var(--card-bg, #fff)',
                    color: 'var(--text-color)',
                    fontSize: '13px',
                    fontWeight: '600',
                    outline: 'none',
                    cursor: 'pointer'
                  }}
                >
                  {academicYears.map(year => (
                    <option key={year.id} value={year.id}>
                      {year.name}
                    </option>
                  ))}
                </select>
              </div>
            )}
            <span><strong>{regions.length}</strong> Regions</span>
            <span><strong>{zones.length}</strong> Zones</span>
            <span><strong>{schools.length}</strong> Schools</span>
            <span><strong>{totalStudents.toLocaleString()}</strong> Students</span>
          </div>
        </header>

        <main className="content-container">
          {loading ? (
            <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', minHeight: '300px', gap: '16px', color: 'var(--text-muted)' }}>
              <div style={{ width: 40, height: 40, border: '4px solid rgba(0,0,0,0.05)', borderTopColor: 'var(--primary)', borderRadius: '50%', animation: 'spin 1s linear infinite' }} />
              <style>{`@keyframes spin{0%{transform:rotate(0deg)}100%{transform:rotate(360deg)}}`}</style>
              <span>Connecting to database…</span>
            </div>
          ) : (
            children
          )}
        </main>
      </div>
    </div>
  );
};

export default AdminLayout;
