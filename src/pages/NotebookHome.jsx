import React from 'react';
import { Link } from 'react-router-dom';
import { BookOpen, Layers, ArrowRight, Notebook } from 'lucide-react';

const NotebookHome = () => {
  const sections = [
    {
      title: 'NCERT Notebooks',
      description: 'Manage notebook item catalog, class-wise quantity configurations, and distribution analytics for NCERT-curriculum schools.',
      icon: BookOpen,
      path: '/notebooks/ncert/dashboard',
      color: '#4f46e5',
      bg: 'rgba(79,70,229,0.06)',
      border: 'rgba(79,70,229,0.15)',
      btnClass: 'btn-primary',
      shadow: '0 4px 12px rgba(79,70,229,0.15)'
    },
    {
      title: 'Samacheer Notebooks',
      description: 'Manage notebook item catalog, class-wise quantity configurations, and distribution analytics for Samacheer-curriculum schools.',
      icon: Layers,
      path: '/notebooks/samacheer/dashboard',
      color: '#0d9488',
      bg: 'rgba(13,148,136,0.06)',
      border: 'rgba(13,148,136,0.15)',
      btnClass: 'btn-teal',
      shadow: '0 4px 12px rgba(13,148,136,0.15)'
    }
  ];

  return (
    <div className="page-fade-in" style={{ padding: '8px' }}>
      <div className="page-header" style={{ marginBottom: '32px' }}>
        <div className="page-title-group">
          <h1 style={{ fontSize: '2.2rem', fontWeight: '800', color: 'var(--text-main)', letterSpacing: '-0.5px' }}>
            Notebook Management
          </h1>
          <p style={{ color: 'var(--text-muted)' }}>
            Select a curriculum to manage notebook items, class-wise configurations, and distribution records.
          </p>
        </div>
      </div>

      <div className="portal-grid in-app">
        {sections.map((section) => {
          const Icon = section.icon;
          return (
            <div
              key={section.title}
              className="portal-card light-theme"
              style={{ display: 'flex', flexDirection: 'column', height: '100%', justifyContent: 'space-between' }}
            >
              <div style={{ display: 'flex', gap: '24px', alignItems: 'flex-start', width: '100%' }}>
                <div
                  style={{
                    width: '64px', height: '64px', borderRadius: '16px',
                    background: section.bg, border: `1.5px solid ${section.border}`,
                    display: 'flex', alignItems: 'center', justifyContent: 'center',
                    color: section.color, flexShrink: 0
                  }}
                >
                  <Icon size={28} />
                </div>
                <div style={{ flexGrow: 1 }}>
                  <h2 style={{ fontSize: '1.45rem', fontWeight: '700', marginBottom: '8px', color: section.color }}>
                    {section.title}
                  </h2>
                  <p style={{ fontSize: '0.925rem', lineHeight: '1.6', marginBottom: '24px', color: 'var(--text-muted)' }}>
                    {section.description}
                  </p>
                </div>
              </div>

              <div style={{ width: '100%', marginTop: 'auto', paddingTop: '16px' }}>
                <Link
                  to={section.path}
                  className={`btn ${section.btnClass}`}
                  style={{
                    display: 'flex', alignItems: 'center', justifyContent: 'center',
                    gap: '10px', width: '100%', padding: '12px 24px',
                    fontSize: '0.95rem', fontWeight: '600', borderRadius: '10px',
                    textDecoration: 'none', boxShadow: section.shadow, transition: 'all 0.25s ease'
                  }}
                >
                  <span>Open {section.title}</span>
                  <ArrowRight size={18} />
                </Link>
              </div>
            </div>
          );
        })}
      </div>
    </div>
  );
};

export default NotebookHome;
