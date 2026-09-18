import React, { useState, useContext, useEffect } from 'react';
import { useNavigate } from 'react-router-dom';
import { ShieldCheck, User, Lock, ArrowRight, BookOpen, Shirt, Users, TrendingUp } from 'lucide-react';
import { AuthContext } from '../../context/AuthContext';

const LoginScreen = () => {
  const [username, setUsername] = useState('');
  const [password, setPassword] = useState('');
  const [error, setError] = useState('');
  const [loading, setLoading] = useState(false);
  const [mounted, setMounted] = useState(false);
  const { login, token } = useContext(AuthContext);
  const navigate = useNavigate();

  useEffect(() => {
    setMounted(true);
  }, []);

  useEffect(() => {
    if (token) {
      navigate('/portal', { replace: true });
    }
  }, [token, navigate]);

  const handleLogin = async (e) => {
    e.preventDefault();
    setError('');
    setLoading(true);
    
    const result = await login(username, password);
    if (result.success) {
      navigate('/portal');
    } else {
      setError(result.error || 'Invalid credentials');
    }
    setLoading(false);
  };

  return (
    <div style={{
      width: '100%',
      minHeight: '100vh',
      display: 'flex',
      fontFamily: '"Inter", "Roboto", sans-serif',
      background: '#f8fafc',
      overflow: 'hidden'
    }}>
      {/* Left Side - Branding & Visuals (Hidden on small screens) */}
      <div className="login-visual-panel" style={{
        flex: '1',
        display: 'flex',
        flexDirection: 'column',
        justifyContent: 'center',
        padding: '60px',
        background: 'linear-gradient(135deg, #1e1b4b 0%, #4338ca 100%)',
        position: 'relative',
        overflow: 'hidden',
        color: 'white',
      }}>
        {/* Background decorative elements */}
        <div style={{ position: 'absolute', top: '-10%', left: '-10%', width: '600px', height: '600px', background: 'radial-gradient(circle, rgba(99,102,241,0.2) 0%, rgba(0,0,0,0) 70%)', borderRadius: '50%' }}></div>
        <div style={{ position: 'absolute', bottom: '-20%', right: '-10%', width: '800px', height: '800px', background: 'radial-gradient(circle, rgba(79,70,229,0.25) 0%, rgba(0,0,0,0) 70%)', borderRadius: '50%' }}></div>
        
        <div style={{ position: 'relative', zIndex: 10, maxWidth: '500px', margin: '0 auto', opacity: mounted ? 1 : 0, transform: mounted ? 'translateY(0)' : 'translateY(20px)', transition: 'all 0.8s cubic-bezier(0.16, 1, 0.3, 1)' }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: '16px', marginBottom: '32px' }}>
            <div style={{ background: 'rgba(255,255,255,0.1)', padding: '16px', borderRadius: '20px', backdropFilter: 'blur(10px)', border: '1px solid rgba(255,255,255,0.2)' }}>
              <ShieldCheck size={40} color="#fff" />
            </div>
            <h1 style={{ fontSize: '2.5rem', fontWeight: '800', margin: 0, letterSpacing: '-0.03em' }}>DSE Portal</h1>
          </div>
          
          <h2 style={{ fontSize: '3rem', fontWeight: '800', lineHeight: '1.1', marginBottom: '24px', letterSpacing: '-0.02em' }}>
            Empowering <span style={{ color: '#a5b4fc' }}>Education</span> Infrastructure
          </h2>
          <p style={{ fontSize: '1.1rem', color: '#c7d2fe', lineHeight: '1.6', marginBottom: '48px', fontWeight: '400' }}>
            Comprehensive management system for student data, unified curriculum textbooks, and centralized inventory tracking across all government and aided schools.
          </p>

          <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '20px' }}>
            <div style={{ background: 'rgba(255,255,255,0.05)', padding: '20px', borderRadius: '16px', border: '1px solid rgba(255,255,255,0.1)', backdropFilter: 'blur(10px)' }}>
              <BookOpen size={24} color="#818cf8" style={{ marginBottom: '12px' }} />
              <h3 style={{ fontSize: '1.05rem', margin: '0 0 4px 0', fontWeight: '600' }}>Textbook Hub</h3>
              <p style={{ margin: 0, fontSize: '0.85rem', color: '#a5b4fc', lineHeight: '1.4' }}>Manage NCERT and Samacheer curriculums</p>
            </div>
            <div style={{ background: 'rgba(255,255,255,0.05)', padding: '20px', borderRadius: '16px', border: '1px solid rgba(255,255,255,0.1)', backdropFilter: 'blur(10px)' }}>
              <Shirt size={24} color="#818cf8" style={{ marginBottom: '12px' }} />
              <h3 style={{ fontSize: '1.05rem', margin: '0 0 4px 0', fontWeight: '600' }}>Uniforms</h3>
              <p style={{ margin: 0, fontSize: '0.85rem', color: '#a5b4fc', lineHeight: '1.4' }}>Track cloth meters and tailoring costs</p>
            </div>
            <div style={{ background: 'rgba(255,255,255,0.05)', padding: '20px', borderRadius: '16px', border: '1px solid rgba(255,255,255,0.1)', backdropFilter: 'blur(10px)' }}>
              <Users size={24} color="#818cf8" style={{ marginBottom: '12px' }} />
              <h3 style={{ fontSize: '1.05rem', margin: '0 0 4px 0', fontWeight: '600' }}>Student DB</h3>
              <p style={{ margin: 0, fontSize: '0.85rem', color: '#a5b4fc', lineHeight: '1.4' }}>Detailed class and community counts</p>
            </div>
            <div style={{ background: 'rgba(255,255,255,0.05)', padding: '20px', borderRadius: '16px', border: '1px solid rgba(255,255,255,0.1)', backdropFilter: 'blur(10px)' }}>
              <TrendingUp size={24} color="#818cf8" style={{ marginBottom: '12px' }} />
              <h3 style={{ fontSize: '1.05rem', margin: '0 0 4px 0', fontWeight: '600' }}>Live Analytics</h3>
              <p style={{ margin: 0, fontSize: '0.85rem', color: '#a5b4fc', lineHeight: '1.4' }}>Real-time zonal distribution reports</p>
            </div>
          </div>
        </div>
      </div>

      {/* Right Side - Login Form */}
      <div style={{
        flex: '1',
        display: 'flex',
        flexDirection: 'column',
        justifyContent: 'center',
        alignItems: 'center',
        padding: '24px',
        background: '#ffffff',
        position: 'relative'
      }}>
        <div style={{ 
          width: '100%', 
          maxWidth: '420px',
          opacity: mounted ? 1 : 0, 
          transform: mounted ? 'translateX(0)' : 'translateX(20px)', 
          transition: 'all 0.8s cubic-bezier(0.16, 1, 0.3, 1) 0.1s'
        }}>
          <div style={{ textAlign: 'center', marginBottom: '40px' }}>
            <h2 style={{ fontSize: '2rem', fontWeight: '800', color: '#0f172a', marginBottom: '8px', letterSpacing: '-0.02em' }}>Welcome Back</h2>
            <p style={{ color: '#64748b', fontSize: '1rem' }}>Enter your credentials to access the admin portal</p>
          </div>

          {error && (
            <div style={{ 
              background: '#fef2f2', 
              border: '1px solid #fecaca', 
              color: '#ef4444', 
              padding: '14px', 
              borderRadius: '12px', 
              marginBottom: '24px',
              fontSize: '0.9rem',
              textAlign: 'center',
              fontWeight: '600',
              display: 'flex',
              alignItems: 'center',
              justifyContent: 'center',
              gap: '8px',
              animation: 'shake 0.5s cubic-bezier(.36,.07,.19,.97) both'
            }}>
              {error}
            </div>
          )}

          <form onSubmit={handleLogin} style={{ display: 'flex', flexDirection: 'column', gap: '24px' }}>
            <div className="input-group">
              <label style={{ display: 'block', color: '#334155', marginBottom: '8px', fontSize: '0.9rem', fontWeight: '600' }}>Username</label>
              <div style={{ position: 'relative' }}>
                <div style={{ position: 'absolute', left: '16px', top: '50%', transform: 'translateY(-50%)', color: '#94a3b8' }}>
                  <User size={18} />
                </div>
                <input 
                  type="text" 
                  name="username"
                  autoComplete="username"
                  value={username}
                  onChange={(e) => setUsername(e.target.value)}
                  required
                  style={{
                    width: '100%',
                    padding: '16px 16px 16px 44px',
                    background: '#f8fafc',
                    border: '1px solid #e2e8f0',
                    borderRadius: '14px',
                    color: '#0f172a',
                    fontSize: '1rem',
                    outline: 'none',
                    transition: 'all 0.3s ease',
                  }}
                  placeholder="admin"
                  onFocus={(e) => { 
                    e.target.style.background = '#ffffff'; 
                    e.target.style.borderColor = '#4f46e5'; 
                    e.target.style.boxShadow = '0 0 0 4px rgba(79, 70, 229, 0.1)'; 
                    e.target.previousSibling.style.color = '#4f46e5';
                  }}
                  onBlur={(e) => { 
                    e.target.style.background = '#f8fafc'; 
                    e.target.style.borderColor = '#e2e8f0'; 
                    e.target.style.boxShadow = 'none'; 
                    e.target.previousSibling.style.color = '#94a3b8';
                  }}
                />
              </div>
            </div>
            
            <div className="input-group">
              <label style={{ display: 'block', color: '#334155', marginBottom: '8px', fontSize: '0.9rem', fontWeight: '600' }}>Password</label>
              <div style={{ position: 'relative' }}>
                <div style={{ position: 'absolute', left: '16px', top: '50%', transform: 'translateY(-50%)', color: '#94a3b8' }}>
                  <Lock size={18} />
                </div>
                <input 
                  type="password" 
                  name="password"
                  autoComplete="current-password"
                  value={password}
                  onChange={(e) => setPassword(e.target.value)}
                  required
                  style={{
                    width: '100%',
                    padding: '16px 16px 16px 44px',
                    background: '#f8fafc',
                    border: '1px solid #e2e8f0',
                    borderRadius: '14px',
                    color: '#0f172a',
                    fontSize: '1rem',
                    outline: 'none',
                    transition: 'all 0.3s ease',
                  }}
                  placeholder="••••••••"
                  onFocus={(e) => { 
                    e.target.style.background = '#ffffff'; 
                    e.target.style.borderColor = '#4f46e5'; 
                    e.target.style.boxShadow = '0 0 0 4px rgba(79, 70, 229, 0.1)'; 
                    e.target.previousSibling.style.color = '#4f46e5';
                  }}
                  onBlur={(e) => { 
                    e.target.style.background = '#f8fafc'; 
                    e.target.style.borderColor = '#e2e8f0'; 
                    e.target.style.boxShadow = 'none'; 
                    e.target.previousSibling.style.color = '#94a3b8';
                  }}
                />
              </div>
            </div>

            <button 
              type="submit" 
              disabled={loading}
              style={{
                width: '100%',
                padding: '16px',
                background: 'linear-gradient(135deg, #4f46e5 0%, #4338ca 100%)',
                color: 'white',
                border: 'none',
                borderRadius: '14px',
                fontSize: '1.05rem',
                fontWeight: '600',
                cursor: loading ? 'not-allowed' : 'pointer',
                marginTop: '12px',
                transition: 'all 0.3s ease',
                opacity: loading ? 0.8 : 1,
                display: 'flex',
                justifyContent: 'center',
                alignItems: 'center',
                gap: '8px',
                boxShadow: '0 4px 12px rgba(79, 70, 229, 0.25)'
              }}
              onMouseOver={(e) => { if(!loading) e.target.style.transform = 'translateY(-2px)'; e.target.style.boxShadow = '0 6px 20px rgba(79, 70, 229, 0.3)'; }}
              onMouseOut={(e) => { if(!loading) e.target.style.transform = 'translateY(0)'; e.target.style.boxShadow = '0 4px 12px rgba(79, 70, 229, 0.25)'; }}
            >
              {loading ? (
                <div style={{ display: 'inline-block', width: '20px', height: '20px', border: '3px solid rgba(255,255,255,0.3)', borderRadius: '50%', borderTopColor: '#fff', animation: 'spin 1s ease-in-out infinite' }} />
              ) : (
                <>Sign In <ArrowRight size={18} /></>
              )}
            </button>
          </form>

          <div style={{ textAlign: 'center', marginTop: '32px' }}>
            <p style={{ color: '#94a3b8', fontSize: '0.85rem' }}>
              Secure DSE System Portal &copy; {new Date().getFullYear()}
            </p>
          </div>
        </div>
      </div>
      
      <style>{`
        @keyframes spin {
          to { transform: rotate(360deg); }
        }
        @keyframes shake {
          10%, 90% { transform: translate3d(-1px, 0, 0); }
          20%, 80% { transform: translate3d(2px, 0, 0); }
          30%, 50%, 70% { transform: translate3d(-4px, 0, 0); }
          40%, 60% { transform: translate3d(4px, 0, 0); }
        }
        @media (max-width: 900px) {
          .login-visual-panel {
            display: none !important;
          }
        }
      `}</style>
    </div>
  );
};

export default LoginScreen;
