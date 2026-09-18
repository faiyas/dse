import React from 'react';
import { Link } from 'react-router-dom';
import { BookOpen, Layers, ArrowRight } from 'lucide-react';

const TextbookHome = () => {
  const sections = [
    {
      title: 'NCERT Syllabus',
      description: 'National Council of Educational Research and Training textbooks catalog, school distribution ledgers, and distribution analytics reports.',
      themeClass: 'textbooks-theme',
      icon: BookOpen,
      path: '/textbooks/ncert/dashboard',
      buttonText: 'Explore NCERT Syllabus'
    },
    {
      title: 'Samacheer Kalvi',
      description: 'Tamil Nadu State Board Samacheer Kalvi textbooks catalog, school distribution ledgers, and distribution analytics reports.',
      themeClass: 'admin-theme',
      icon: Layers,
      path: '/textbooks/samacheer/dashboard',
      buttonText: 'Explore Samacheer Kalvi'
    }
  ];

  return (
    <div className="page-fade-in" style={{ padding: '8px' }}>
      <div className="page-header" style={{ marginBottom: '32px' }}>
        <div className="page-title-group">
          <h1 style={{ fontSize: '2.2rem', fontWeight: '800', color: 'var(--text-main)', letterSpacing: '-0.5px' }}>Textbook Database</h1>
          <p style={{ color: 'var(--text-muted)' }}>Select a syllabus database to manage book master logs, record distributions, or view zonal reports.</p>
        </div>
      </div>

      <div className="portal-grid in-app">
        {sections.map((section) => {
          const Icon = section.icon;
          const isNCERT = section.themeClass === 'textbooks-theme';
          return (
            <div key={section.title} className="portal-card light-theme" style={{ display: 'flex', flexDirection: 'column', height: '100%', justifyContent: 'space-between' }}>
              <div style={{ display: 'flex', gap: '24px', alignItems: 'flex-start', width: '100%' }}>
                <div className={`portal-card-icon ${section.themeClass}`} style={{ flexShrink: 0 }}>
                  <Icon size={28} />
                </div>
                <div style={{ flexGrow: 1 }}>
                  <h2 style={{ fontSize: '1.45rem', fontWeight: '700', marginBottom: '8px' }}>{section.title}</h2>
                  <p style={{ fontSize: '0.925rem', lineHeight: '1.6', marginBottom: '24px', color: 'var(--text-muted)' }}>{section.description}</p>
                </div>
              </div>

              <div style={{ width: '100%', marginTop: 'auto', paddingTop: '16px' }}>
                <Link
                  to={section.path}
                  className={`btn ${isNCERT ? 'btn-primary' : 'btn-teal'}`}
                  style={{
                    display: 'flex',
                    alignItems: 'center',
                    justifyContent: 'center',
                    gap: '10px',
                    width: '100%',
                    padding: '12px 24px',
                    fontSize: '0.95rem',
                    fontWeight: '600',
                    borderRadius: '10px',
                    textDecoration: 'none',
                    boxShadow: isNCERT ? '0 4px 12px rgba(79, 70, 229, 0.15)' : '0 4px 12px rgba(13, 148, 136, 0.15)',
                    transition: 'all 0.25s ease'
                  }}
                >
                  <span>{section.buttonText}</span>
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

export default TextbookHome;
